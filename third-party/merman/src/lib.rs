use std::{ffi::c_void, slice, str, time::Duration};

use merman::{
    DrawListRequest, LayoutBackend, MermaidConfig, OperationControl, PngRequest, Renderer,
    SvgRequest,
};
use merman_export::{NativeFontContext, NativeFontLimits, RasterOptions, RasterSizeLimit};
use serde_json::{Value, json};

const MAX_SOURCE_BYTES: usize = 64 * 1024;
const MAX_DRAW_LIST_BYTES: usize = 512 * 1024;
const MAX_PNG_BYTES: usize = 4 * 1024 * 1024;
const MAX_FONT_BYTES: usize = 16 * 1024 * 1024;

type WriteDiagram = unsafe extern "C" fn(*mut c_void, *const u8, usize) -> i32;

#[repr(C)]
pub struct DiagramFont {
    bytes: *const u8,
    length: usize,
}

fn renderer(palette: Value, layout: LayoutBackend) -> Option<Renderer> {
    Renderer::builder()
        .with_site_config(MermaidConfig::from_value(json!({
            "look": "classic",
            "theme": "base",
            "themeVariables": palette,
            "securityLevel": "strict",
            "fontFamily": "Helvetica, Arial, sans-serif",
            "maxTextSize": MAX_SOURCE_BYTES,
            "maxEdges": 300,
            "htmlLabels": false,
            "flowchart": {"htmlLabels": false, "nodeSpacing": 28, "rankSpacing": 38, "padding": 12},
            "sequence": {
                "wrap": true, "mirrorActors": false,
                "width": 116, "height": 38, "diagramMarginX": 10,
                "actorMargin": 18, "boxMargin": 6, "noteMargin": 9,
                "messageMargin": 22, "wrapPadding": 9
            },
        })))
        .with_default_layout(layout)
        .build()
        .ok()
}

fn draw_list(renderer: &Renderer, source: &str) -> Option<Vec<u8>> {
    let request = DrawListRequest::default().with_expand_markers(true);
    let control = OperationControl::new().with_deadline(Duration::from_secs(1));
    let list = renderer
        .render_draw_list_json_with(source, request, control)
        .ok()?;
    (list.len() <= MAX_DRAW_LIST_BYTES).then(|| list.into_bytes())
}

fn raster(
    renderer: &Renderer,
    palette: Value,
    source: &str,
    fonts: Vec<Vec<u8>>,
    max_side: u32,
    matte: &str,
) -> Option<Vec<u8>> {
    let control = OperationControl::new().with_deadline(Duration::from_secs(3));
    let limits = NativeFontLimits {
        max_files: 3,
        max_bytes: MAX_FONT_BYTES,
        ..Default::default()
    };
    let fonts = NativeFontContext::from_font_bytes(fonts, limits, &control).ok()?;
    let mut svg = SvgRequest::default();
    svg.environment = svg
        .environment
        .with_native_font_context(fonts.clone())
        .ok()?
        .with_automatic_native_font_measurement(false);
    let options = RasterOptions::default()
        .with_scale(2.0)
        .with_matte(matte)
        .with_size_limit(RasterSizeLimit::new(
            Some(max_side),
            Some(max_side),
            Some(u64::from(max_side).pow(2)),
        ))
        .with_font_context(fonts);
    let request = PngRequest::default().with_svg(svg).with_options(options);
    let output = match renderer.render_png_with(source, request.clone(), control.clone()) {
        Ok(output) => output,
        Err(_) => {
            // Mind maps use a tree backend. Dagre is available on this build
            // even when the selected family has no Shoal layout.
            let classic = self::renderer(palette, LayoutBackend::Dagre)?;
            classic.render_png_with(source, request, control).ok()?
        }
    };
    let bytes = output.bytes();
    (bytes.len() <= MAX_PNG_BYTES).then(|| bytes.to_vec())
}

// The writer receives borrowed bytes for the duration of the call. The caller
// supplies UTF-8 source, a host-owned style, and optionally local font data.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn CGXMermanRender(
    input: *const u8,
    length: usize,
    style: *const u8,
    style_length: usize,
    fonts: *const DiagramFont,
    font_count: usize,
    raster_side: u32,
    write: Option<WriteDiagram>,
    context: *mut c_void,
) -> i32 {
    let Some(write) = write else { return 1 };
    if input.is_null() || length == 0 || length > MAX_SOURCE_BYTES || style_length > 4096 {
        return 1;
    }
    // SAFETY: The C caller owns, and keeps readable, each input buffer for this call.
    let Ok(source) = str::from_utf8(unsafe { slice::from_raw_parts(input, length) }) else {
        return 1;
    };
    let palette = if style_length > 0 && !style.is_null() {
        let Ok(value) =
            serde_json::from_slice(unsafe { slice::from_raw_parts(style, style_length) })
        else {
            return 1;
        };
        value
    } else {
        json!({"fontSize": "14px", "fontFamily": "Helvetica, Arial, sans-serif"})
    };
    let matte = palette
        .get("background")
        .and_then(Value::as_str)
        .unwrap_or("#ffffff")
        .to_owned();
    let Some(renderer) = renderer(palette.clone(), LayoutBackend::Shoal) else {
        return 2;
    };
    let result = if raster_side == 0 {
        draw_list(&renderer, source)
    } else {
        if fonts.is_null() || !(1..=3).contains(&font_count) || raster_side > 1536 {
            return 1;
        }
        let mut admitted = Vec::with_capacity(font_count);
        let mut total = 0;
        for font in unsafe { slice::from_raw_parts(fonts, font_count) } {
            if font.bytes.is_null() || font.length == 0 || font.length > MAX_FONT_BYTES - total {
                return 1;
            }
            total += font.length;
            admitted.push(unsafe { slice::from_raw_parts(font.bytes, font.length) }.to_vec());
        }
        raster(&renderer, palette, source, admitted, raster_side, &matte)
    };
    let Some(bytes) = result else { return 2 };
    // SAFETY: The writer is supplied by the caller and the result lives through the call.
    unsafe { write(context, bytes.as_ptr(), bytes.len()) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn CGXMermanDrawList(
    input: *const u8,
    length: usize,
    write: Option<WriteDiagram>,
    context: *mut c_void,
) -> i32 {
    unsafe {
        CGXMermanRender(
            input,
            length,
            std::ptr::null(),
            0,
            std::ptr::null(),
            0,
            0,
            write,
            context,
        )
    }
}
