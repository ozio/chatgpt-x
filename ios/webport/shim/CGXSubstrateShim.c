/* Embedded ARMv7/Thumb-2 hooking shim for bundled WebPort when system
 * Cydia Substrate is absent. Implements only the four symbols used by
 * STBridge.dylib, WK26.dylib and libWK26Fix.dylib using public Mach/dyld/ObjC
 * APIs: MSGetImageByName, MSFindSymbol, MSHookMessageEx, MSHookFunction.
 */
#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>
#include <string.h>
#include <stdlib.h>
#include <dlfcn.h>
#include <pthread.h>
#include <mach/mach.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include <libkern/OSCacheControl.h>
#include <objc/runtime.h>

typedef const void *MSImageRef;

typedef struct {
    const struct mach_header *header;
    intptr_t slide;
    const char *path;
} CGXImage;

static pthread_mutex_t g_hook_lock = PTHREAD_MUTEX_INITIALIZER;

static uint8_t *alloc_trampoline_page(size_t *out_size) {
    vm_address_t addr = 0;
    vm_size_t sz = vm_page_size ? vm_page_size : 4096;
    if (vm_allocate(mach_task_self(), &addr, sz, VM_FLAGS_ANYWHERE) != KERN_SUCCESS)
        return NULL;
    *out_size = (size_t)sz;
    return (uint8_t *)addr;
}

static bool finalize_trampoline_rx(void *page, size_t page_size, size_t used_bytes) {
    sys_icache_invalidate(page, used_bytes);
    return vm_protect(mach_task_self(), (vm_address_t)page, page_size,
                      FALSE, VM_PROT_READ | VM_PROT_EXECUTE) == KERN_SUCCESS;
}

static bool patch_code(void *dst, const void *src, size_t len) {
    vm_size_t page_sz = vm_page_size ? vm_page_size : 4096;
    uintptr_t start = (uintptr_t)dst & ~(page_sz - 1);
    uintptr_t end = ((uintptr_t)dst + len + page_sz - 1) & ~(page_sz - 1);
    vm_size_t region = (vm_size_t)(end - start);

    kern_return_t kr = vm_protect(mach_task_self(), (vm_address_t)start, region, FALSE,
                                  VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
    if (kr != KERN_SUCCESS) {
        kr = vm_protect(mach_task_self(), (vm_address_t)start, region, FALSE,
                        VM_PROT_READ | VM_PROT_WRITE);
        if (kr != KERN_SUCCESS) return false;
    }
    memcpy(dst, src, len);
    sys_icache_invalidate(dst, len);
    return vm_protect(mach_task_self(), (vm_address_t)start, region, FALSE,
                      VM_PROT_READ | VM_PROT_EXECUTE) == KERN_SUCCESS;
}

typedef struct {
    uint16_t *p;
    uint16_t *end;
} T2Buf;

static bool t2_emit16(T2Buf *b, uint16_t hw) {
    if (b->p + 1 > b->end) return false;
    *b->p++ = hw;
    return true;
}

static bool t2_emit32(T2Buf *b, uint16_t hw1, uint16_t hw2) {
    if (b->p + 2 > b->end) return false;
    *b->p++ = hw1;
    *b->p++ = hw2;
    return true;
}

static bool t2_emit_word(T2Buf *b, uint32_t w) {
    if (b->p + 2 > b->end) return false;
    *b->p++ = (uint16_t)(w & 0xFFFFu);
    *b->p++ = (uint16_t)(w >> 16);
    return true;
}

static bool t2_emit_movw(T2Buf *b, unsigned rd, uint16_t imm16) {
    uint16_t imm4 = (imm16 >> 12) & 0xFu;
    uint16_t i = (imm16 >> 11) & 1u;
    uint16_t imm3 = (imm16 >> 8) & 7u;
    uint16_t imm8 = imm16 & 0xFFu;
    return t2_emit32(b, (uint16_t)(0xF240u | (i << 10) | imm4),
                     (uint16_t)((imm3 << 12) | ((rd & 0xFu) << 8) | imm8));
}

static bool t2_emit_movt(T2Buf *b, unsigned rd, uint16_t imm16) {
    uint16_t imm4 = (imm16 >> 12) & 0xFu;
    uint16_t i = (imm16 >> 11) & 1u;
    uint16_t imm3 = (imm16 >> 8) & 7u;
    uint16_t imm8 = imm16 & 0xFFu;
    return t2_emit32(b, (uint16_t)(0xF2C0u | (i << 10) | imm4),
                     (uint16_t)((imm3 << 12) | ((rd & 0xFu) << 8) | imm8));
}

static bool t2_emit_mov32(T2Buf *b, unsigned rd, uint32_t val) {
    return t2_emit_movw(b, rd, (uint16_t)(val & 0xFFFFu)) &&
           t2_emit_movt(b, rd, (uint16_t)(val >> 16));
}

static bool t2_emit_abs_jump(T2Buf *b, uint32_t target) {
    if (((uintptr_t)b->p & 2u) != 0 && !t2_emit16(b, 0xBF00u)) return false;
    return t2_emit32(b, 0xF8DFu, 0xF000u) && t2_emit_word(b, target);
}

static bool is_thumb32(uint16_t hw) {
    uint16_t top = hw & 0xF800u;
    return top == 0xE800u || top == 0xF000u || top == 0xF800u;
}

static int32_t sign_extend(uint32_t val, unsigned bits) {
    uint32_t m = 1u << (bits - 1);
    return (int32_t)((val ^ m) - m);
}

static uint32_t arm_ror(uint32_t v, unsigned r) {
    return r ? ((v >> r) | (v << (32 - r))) : v;
}

static bool hook_thumb(uintptr_t addr, void *replace, void **result) {
    size_t patch_len = ((addr & 2u) == 0) ? 8 : 10;
    size_t off = 0;
    int it_rem = 0;
    bool has_branch = false;
    while (off < patch_len || it_rem > 0) {
        uint16_t hw1 = *(const uint16_t *)(addr + off);
        size_t ilen = is_thumb32(hw1) ? 4 : 2;
        if (it_rem > 0) {
            it_rem--;
        } else if (ilen == 2 && (hw1 & 0xFF00u) == 0xBF00u && (hw1 & 0x000Fu) != 0) {
            it_rem = 4 - __builtin_ctz(hw1 & 0x000Fu);
            has_branch = true;
        } else if (ilen == 2 && ((hw1 & 0xF000u) == 0xD000u || (hw1 & 0xF500u) == 0xB100u)) {
            has_branch = true;
        } else if (ilen == 4) {
            uint16_t hw2 = *(const uint16_t *)(addr + off + 2);
            if ((hw1 & 0xF800u) == 0xF000u && (hw2 & 0xD000u) == 0x8000u)
                has_branch = true;
        }
        /* Refuse to overwrite past an unconditional return or tail branch if
         * trailing bytes are not NOP padding, which would corrupt an adjacent
         * function (e.g. 2-byte `bx lr` or 4-byte `b.w` stubs in system WebKit). */
        if (!has_branch && it_rem == 0 && off + ilen < patch_len) {
            bool is_end = false;
            if (ilen == 2 && (hw1 == 0x4770u || (hw1 & 0xFF00u) == 0xBD00u || (hw1 & 0xF800u) == 0xE000u)) {
                is_end = true;
            } else if (ilen == 4) {
                uint16_t hw2 = *(const uint16_t *)(addr + off + 2);
                if ((hw1 == 0xE8BDu && (hw2 & 0x8000u)) ||
                    ((hw1 & 0xF800u) == 0xF000u && (hw2 & 0xD000u) == 0x9000u))
                    is_end = true;
            }
            if (is_end) {
                bool only_nop = true;
                for (size_t p = off + ilen; p < patch_len; p += 2) {
                    uint16_t pad = *(const uint16_t *)(addr + p);
                    if (pad != 0xBF00u && pad != 0x46C0u) { only_nop = false; break; }
                }
                if (!only_nop) {
                    if (result) *result = (void *)(addr | 1u);
                    return false;
                }
            }
        }
        off += ilen;
        if (off > 32) return false;
    }

    size_t tramp_size = 0;
    uint8_t *tramp = alloc_trampoline_page(&tramp_size);
    if (!tramp) return false;
    T2Buf tb = { (uint16_t *)tramp, (uint16_t *)(tramp + 256) };

    size_t cur = 0;
    bool ok = true;
    while (cur < off && ok) {
        uintptr_t pc = addr + cur;
        uint16_t hw1 = *(const uint16_t *)pc;
        if (!is_thumb32(hw1)) {
            if ((hw1 & 0xF800u) == 0x4800u) {
                /* LDR Rt, [PC, #imm8*4] */
                unsigned rt = (hw1 >> 8) & 7u;
                uint32_t lit = ((uint32_t)(pc + 4) & ~3u) + ((uint32_t)(hw1 & 0xFFu) << 2);
                ok = t2_emit_mov32(&tb, rt, lit) &&
                     t2_emit16(&tb, (uint16_t)(0x6800u | (rt << 3) | rt));
            } else if ((hw1 & 0xF800u) == 0xA000u) {
                /* ADR Rt, #imm8*4 */
                unsigned rt = (hw1 >> 8) & 7u;
                uint32_t val = ((uint32_t)(pc + 4) & ~3u) + ((uint32_t)(hw1 & 0xFFu) << 2);
                ok = t2_emit_mov32(&tb, rt, val);
            } else if ((hw1 & 0xFF78u) == 0x4478u) {
                /* ADD Rdn, PC */
                unsigned rdn = ((hw1 & 0x80u) >> 4) | (hw1 & 7u);
                unsigned tmp = (rdn == 12) ? 11 : 12;
                ok = t2_emit32(&tb, 0xF84Du, (uint16_t)((tmp << 12) | 0x0D04u)) &&
                     t2_emit_mov32(&tb, tmp, (uint32_t)(pc + 4)) &&
                     t2_emit16(&tb, (uint16_t)(0x4400u | ((rdn & 8u) << 4) | (tmp << 3) | (rdn & 7u))) &&
                     t2_emit32(&tb, 0xF85Du, (uint16_t)((tmp << 12) | 0x0B04u));
            } else if ((hw1 & 0xF800u) == 0xE000u) {
                /* B.N imm11 */
                int32_t disp = sign_extend((hw1 & 0x7FFu) << 1, 12);
                uint32_t target = (uint32_t)((intptr_t)(pc + 4) + disp) | 1u;
                ok = t2_emit_abs_jump(&tb, target);
            } else if ((hw1 & 0xF000u) == 0xD000u && ((hw1 >> 8) & 0xFu) < 14) {
                /* B<cc>.N imm8 */
                unsigned cond = (hw1 >> 8) & 0xFu;
                int32_t disp = sign_extend((hw1 & 0xFFu) << 1, 9);
                uint32_t target = (uint32_t)((intptr_t)(pc + 4) + disp) | 1u;
                uint16_t *br = tb.p;
                ok = t2_emit16(&tb, 0xBF00u) && t2_emit_abs_jump(&tb, target);
                if (ok) {
                    intptr_t skip = ((uintptr_t)tb.p - ((uintptr_t)br + 4)) >> 1;
                    *br = (uint16_t)(0xD000u | ((cond ^ 1u) << 8) | (skip & 0xFFu));
                }
            } else if ((hw1 & 0xF500u) == 0xB100u) {
                /* CBZ/CBNZ Rn, imm */
                unsigned nz = (hw1 >> 11) & 1u;
                unsigned rn = hw1 & 7u;
                uint32_t imm = (((hw1 >> 9) & 1u) << 6) | (((hw1 >> 3) & 0x1Fu) << 1);
                uint32_t target = (uint32_t)(pc + 4 + imm) | 1u;
                uint16_t *br = tb.p;
                ok = t2_emit16(&tb, 0xBF00u) && t2_emit_abs_jump(&tb, target);
                if (ok) {
                    uint32_t skip = (uint32_t)((uintptr_t)tb.p - ((uintptr_t)br + 4));
                    *br = (uint16_t)(0xB100u | ((nz ^ 1u) << 11) | (((skip >> 6) & 1u) << 9) | (((skip >> 1) & 0x1Fu) << 3) | rn);
                }
            } else {
                ok = t2_emit16(&tb, hw1);
            }
            cur += 2;
        } else {
            uint16_t hw2 = *(const uint16_t *)(pc + 2);
            if ((hw1 & 0xFF7Fu) == 0xF85Fu) {
                /* LDR.W Rt, [PC, #+-imm12] */
                unsigned u = (hw1 >> 7) & 1u;
                unsigned rt = (hw2 >> 12) & 0xFu;
                uint32_t imm12 = hw2 & 0xFFFu;
                uint32_t base = (uint32_t)(pc + 4) & ~3u;
                uint32_t lit = u ? (base + imm12) : (base - imm12);
                if (rt == 15) {
                    ok = t2_emit_abs_jump(&tb, *(const uint32_t *)lit);
                } else {
                    ok = t2_emit_mov32(&tb, rt, lit) &&
                         t2_emit32(&tb, (uint16_t)(0xF8D0u | rt), (uint16_t)(rt << 12));
                }
            } else if (((hw1 & 0xFBFFu) == 0xF20Fu || (hw1 & 0xFBFFu) == 0xF2AFu) && (hw2 & 0x8000u) == 0) {
                /* ADR.W Rd, label (ADDW/SUBW Rd, PC, #imm12) */
                bool is_add = (hw1 & 0x00A0u) == 0;
                unsigned rd = (hw2 >> 8) & 0xFu;
                uint32_t imm12 = (((hw1 >> 10) & 1u) << 11) | (((hw2 >> 12) & 7u) << 8) | (hw2 & 0xFFu);
                uint32_t base = (uint32_t)(pc + 4) & ~3u;
                uint32_t val = is_add ? (base + imm12) : (base - imm12);
                ok = t2_emit_mov32(&tb, rd, val);
            } else if ((hw1 & 0xF800u) == 0xF000u && (hw2 & 0xD000u) == 0x9000u) {
                /* B.W */
                uint32_t s = (hw1 >> 10) & 1u, j1 = (hw2 >> 13) & 1u, j2 = (hw2 >> 11) & 1u;
                uint32_t i1 = (~(j1 ^ s)) & 1u, i2 = (~(j2 ^ s)) & 1u;
                uint32_t imm = (s << 24) | (i1 << 23) | (i2 << 22) | ((hw1 & 0x3FFu) << 12) | ((hw2 & 0x7FFu) << 1);
                uint32_t target = (uint32_t)((intptr_t)(pc + 4) + sign_extend(imm, 25)) | 1u;
                ok = t2_emit_abs_jump(&tb, target);
            } else if ((hw1 & 0xF800u) == 0xF000u && (hw2 & 0xD000u) == 0xD000u) {
                /* BL */
                uint32_t s = (hw1 >> 10) & 1u, j1 = (hw2 >> 13) & 1u, j2 = (hw2 >> 11) & 1u;
                uint32_t i1 = (~(j1 ^ s)) & 1u, i2 = (~(j2 ^ s)) & 1u;
                uint32_t imm = (s << 24) | (i1 << 23) | (i2 << 22) | ((hw1 & 0x3FFu) << 12) | ((hw2 & 0x7FFu) << 1);
                uint32_t target = (uint32_t)((intptr_t)(pc + 4) + sign_extend(imm, 25)) | 1u;
                ok = t2_emit_mov32(&tb, 12, target) && t2_emit16(&tb, 0x47E0u);
            } else if ((hw1 & 0xF800u) == 0xF000u && (hw2 & 0xD001u) == 0xC000u) {
                /* BLX imm */
                uint32_t s = (hw1 >> 10) & 1u, j1 = (hw2 >> 13) & 1u, j2 = (hw2 >> 11) & 1u;
                uint32_t i1 = (~(j1 ^ s)) & 1u, i2 = (~(j2 ^ s)) & 1u;
                uint32_t imm = (s << 24) | (i1 << 23) | (i2 << 22) | ((hw1 & 0x3FFu) << 12) | ((hw2 & 0x7FEu) << 1);
                uint32_t target = (uint32_t)((intptr_t)((pc + 4) & ~3u) + sign_extend(imm, 25));
                ok = t2_emit_mov32(&tb, 12, target) && t2_emit16(&tb, 0x47E0u);
            } else if ((hw1 & 0xF800u) == 0xF000u && (hw2 & 0xD000u) == 0x8000u && (((hw1 >> 6) & 0xFu) < 14)) {
                /* B<cc>.W */
                unsigned cond = (hw1 >> 6) & 0xFu;
                uint32_t s = (hw1 >> 10) & 1u, j1 = (hw2 >> 13) & 1u, j2 = (hw2 >> 11) & 1u;
                uint32_t imm = (s << 20) | (j2 << 19) | (j1 << 18) | ((hw1 & 0x3Fu) << 12) | ((hw2 & 0x7FFu) << 1);
                uint32_t target = (uint32_t)((intptr_t)(pc + 4) + sign_extend(imm, 21)) | 1u;
                uint16_t *br = tb.p;
                ok = t2_emit16(&tb, 0xBF00u) && t2_emit_abs_jump(&tb, target);
                if (ok) {
                    intptr_t skip = ((uintptr_t)tb.p - ((uintptr_t)br + 4)) >> 1;
                    *br = (uint16_t)(0xD000u | ((cond ^ 1u) << 8) | (skip & 0xFFu));
                }
            } else {
                ok = t2_emit32(&tb, hw1, hw2);
            }
            cur += 4;
        }
    }

    if (ok) ok = t2_emit_abs_jump(&tb, (uint32_t)((addr + off) | 1u));
    if (ok) ok = finalize_trampoline_rx(tramp, tramp_size, (size_t)((uint8_t *)tb.p - tramp));
    if (!ok) {
        vm_deallocate(mach_task_self(), (vm_address_t)tramp, tramp_size);
        return false;
    }

    uint16_t patch[5];
    size_t pi = 0;
    if ((addr & 2u) != 0) patch[pi++] = 0xBF00u;
    patch[pi++] = 0xF8DFu;
    patch[pi++] = 0xF000u;
    uint32_t rep = (uint32_t)(uintptr_t)replace;
    patch[pi++] = (uint16_t)(rep & 0xFFFFu);
    patch[pi++] = (uint16_t)(rep >> 16);

    if (!patch_code((void *)addr, patch, pi * 2)) {
        vm_deallocate(mach_task_self(), (vm_address_t)tramp, tramp_size);
        return false;
    }
    if (result) *result = (void *)((uintptr_t)tramp | 1u);
    return true;
}

static bool hook_arm(uintptr_t addr, void *replace, void **result) {
    /* Refuse to overwrite past an unconditional return (`bx lr` / `mov pc, lr`) at offset 0
     * unless offset 4 is NOP padding. */
    uint32_t w0 = *(const uint32_t *)addr;
    if (w0 == 0xE12FFF1Eu || w0 == 0xE1A0F00Eu) {
        uint32_t w1 = *(const uint32_t *)(addr + 4);
        if (w1 != 0xE320F000u && w1 != 0xE1A00000u) {
            if (result) *result = (void *)addr;
            return false;
        }
    }
    size_t tramp_size = 0;
    uint8_t *tramp = alloc_trampoline_page(&tramp_size);
    if (!tramp) return false;
    uint32_t *out = (uint32_t *)tramp;
    for (int i = 0; i < 2; i++) {
        uintptr_t pc = addr + (uintptr_t)(i * 4);
        uint32_t insn = *(const uint32_t *)pc;
        unsigned cond = insn >> 28;
        if (cond != 0xFu && (insn & 0x0F7F0000u) == 0x051F0000u) {
            /* LDR Rd, [PC, #+-imm12] */
            unsigned rd = (insn >> 12) & 0xFu;
            unsigned u = (insn >> 23) & 1u;
            uint32_t imm = insn & 0xFFFu;
            uint32_t lit = (uint32_t)(pc + 8) + (u ? imm : (uint32_t)-(int32_t)imm);
            *out++ = (cond << 28) | 0x03000000u | ((lit & 0xF000u) << 4) | (rd << 12) | (lit & 0xFFFu);
            *out++ = (cond << 28) | 0x03400000u | (((lit >> 16) & 0xF000u) << 4) | (rd << 12) | ((lit >> 16) & 0xFFFu);
            *out++ = (cond << 28) | 0x05900000u | (rd << 16) | (rd << 12);
        } else if (cond != 0xFu && ((insn & 0x0FEF0000u) == 0x028F0000u || (insn & 0x0FEF0000u) == 0x024F0000u)) {
            /* ADD/SUB Rd, PC, #imm (ADR) */
            unsigned rd = (insn >> 12) & 0xFu;
            uint32_t imm = arm_ror(insn & 0xFFu, ((insn >> 8) & 0xFu) * 2u);
            bool is_add = (insn & 0x00800000u) != 0;
            uint32_t val = is_add ? ((uint32_t)(pc + 8) + imm) : ((uint32_t)(pc + 8) - imm);
            *out++ = (cond << 28) | 0x03000000u | ((val & 0xF000u) << 4) | (rd << 12) | (val & 0xFFFu);
            *out++ = (cond << 28) | 0x03400000u | (((val >> 16) & 0xF000u) << 4) | (rd << 12) | ((val >> 16) & 0xFFFu);
        } else if (cond != 0xFu && (insn & 0x0E000000u) == 0x0A000000u) {
            /* B / BL */
            int32_t disp = sign_extend((insn & 0xFFFFFFu) << 2, 26);
            uint32_t target = (uint32_t)((intptr_t)(pc + 8) + disp);
            if (insn & 0x01000000u) {
                *out++ = (cond << 28) | 0x0300C000u | ((target & 0xF000u) << 4) | (target & 0xFFFu);
                *out++ = (cond << 28) | 0x0340C000u | (((target >> 16) & 0xF000u) << 4) | ((target >> 16) & 0xFFFu);
                *out++ = (cond << 28) | 0x012FFF3Cu;
            } else if (cond == 0xEu) {
                *out++ = 0xE51FF004u;
                *out++ = target;
            } else {
                *out++ = ((cond ^ 1u) << 28) | 0x0A000000u; /* B<!cc> +8 (skip LDR PC + target) */
                *out++ = 0xE51FF004u;
                *out++ = target;
            }
        } else {
            *out++ = insn;
        }
    }
    *out++ = 0xE51FF004u;
    *out++ = (uint32_t)(addr + 8);
    if (!finalize_trampoline_rx(tramp, tramp_size, (size_t)((uint8_t *)out - tramp))) {
        vm_deallocate(mach_task_self(), (vm_address_t)tramp, tramp_size);
        return false;
    }

    uint32_t patch[2] = { 0xE51FF004u, (uint32_t)(uintptr_t)replace };
    if (!patch_code((void *)addr, patch, sizeof(patch))) {
        vm_deallocate(mach_task_self(), (vm_address_t)tramp, tramp_size);
        return false;
    }
    if (result) *result = (void *)tramp;
    return true;
}

__attribute__((visibility("default")))
void MSHookFunction(void *symbol, void *replace, void **result) {
    if (!symbol || !replace) return;
    pthread_mutex_lock(&g_hook_lock);
    uintptr_t raw = (uintptr_t)symbol;
    if (raw & 1u) (void)hook_thumb(raw & ~1u, replace, result);
    else (void)hook_arm(raw, replace, result);
    pthread_mutex_unlock(&g_hook_lock);
}

__attribute__((visibility("default")))
void MSHookMessageEx(Class _class, SEL message, IMP hook, IMP *old) {
    if (!_class || !message || !hook) return;
    Method m = class_getInstanceMethod(_class, message);
    if (!m) {
        if (old) *old = NULL;
        return;
    }
    IMP prev = method_getImplementation(m);
    if (old) *old = prev;
    const char *types = method_getTypeEncoding(m);
    if (!class_addMethod(_class, message, hook, types)) {
        method_setImplementation(m, hook);
    }
}

__attribute__((visibility("default")))
MSImageRef MSGetImageByName(const char *file) {
    if (!file) return NULL;
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strcmp(name, file) == 0) {
            CGXImage *img = (CGXImage *)malloc(sizeof(CGXImage));
            if (!img) return NULL;
            img->header = _dyld_get_image_header(i);
            img->slide = _dyld_get_image_vmaddr_slide(i);
            img->path = name;
            return (MSImageRef)img;
        }
    }
    return NULL;
}

__attribute__((visibility("default")))
void *MSFindSymbol(MSImageRef image, const char *name) {
    if (!image || !name) return NULL;
    const CGXImage *img = (const CGXImage *)image;
    const struct mach_header *hdr = img->header;
    if (hdr && hdr->magic == MH_MAGIC) {
        const struct symtab_command *symtab = NULL;
        uintptr_t linkedit = 0;
        const struct load_command *lc = (const struct load_command *)(hdr + 1);
        for (uint32_t i = 0; i < hdr->ncmds; i++) {
            if (lc->cmd == LC_SYMTAB) {
                symtab = (const struct symtab_command *)lc;
            } else if (lc->cmd == LC_SEGMENT) {
                const struct segment_command *seg = (const struct segment_command *)lc;
                if (strcmp(seg->segname, SEG_LINKEDIT) == 0) {
                    linkedit = (uintptr_t)img->slide + seg->vmaddr - seg->fileoff;
                }
            }
            lc = (const struct load_command *)((const uint8_t *)lc + lc->cmdsize);
        }
        if (symtab && linkedit) {
            const struct nlist *syms = (const struct nlist *)(linkedit + symtab->symoff);
            const char *strs = (const char *)(linkedit + symtab->stroff);
            for (uint32_t i = 0; i < symtab->nsyms; i++) {
                uint8_t type = syms[i].n_type;
                if ((type & N_STAB) || (type & N_TYPE) == N_UNDF) continue;
                uint32_t off = syms[i].n_un.n_strx;
                if (off < symtab->strsize && strcmp(strs + off, name) == 0) {
                    uintptr_t addr = (uintptr_t)img->slide + syms[i].n_value;
                    if (syms[i].n_desc & N_ARM_THUMB_DEF) addr |= 1u;
                    return (void *)addr;
                }
            }
        }
    }
    if (img->path && name[0] == '_') {
        void *h = dlopen(img->path, RTLD_NOLOAD);
        if (h) {
            void *p = dlsym(h, name + 1);
            if (p) return p;
        }
    }
    return NULL;
}
