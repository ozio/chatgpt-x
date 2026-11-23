#!/usr/bin/env python3
"""Compile the comparison-only Yozora callbacks into a copy of the engine archive."""
import argparse
import hashlib
import json
from pathlib import Path
import shlex
import shutil
import subprocess

REVISION = "187552e019610d05d4bc2e9eca18f2f4920d50e3"


def insert(source, anchor, text):
    if source.count(anchor) != 1:
        raise RuntimeError(f"Unexpected Yozora source around {anchor}")
    return source.replace(anchor, text)


def network_hook(source):
    source = insert(source, "namespace WebCore {", """// Optional comparison telemetry. The original loader always owns the request.
extern "C" void OR6ComparisonYozoraNetwork(const char*, const char*, const char*, int, const char*) __attribute__((weak_import));

namespace WebCore {
static void comparisonEvent(const char* kind, const URL& url, const URL& target, int code, const String& domain)
{
    if (!OR6ComparisonYozoraNetwork)
        return;
    auto from = url.string().utf8();
    auto to = target.string().utf8();
    auto errorDomain = domain.utf8();
    OR6ComparisonYozoraNetwork(kind, from.data(), to.data(), code, errorDomain.data());
}""")
    source = insert(source, '        if (std::getenv("YOZORA_LOG_REQUESTS") && !error.isCancellation()) {',
        '''        if (!error.isCancellation())
            comparisonEvent("load_error", error.failingURL(), { }, error.errorCode(), error.domain());
        if (std::getenv("YOZORA_LOG_REQUESTS") && !error.isCancellation()) {''')
    source = insert(source, "        ResourceResponse parsed(response);",
        '''        ResourceResponse parsed(response);
        if (!parsed.isRedirection() || parsed.httpStatusCode() == 304)
            comparisonEvent("response", loader->url(), { }, parsed.httpStatusCode(), { });''')
    return insert(source, "            URL next(loader->url(), parsed.httpHeaderField(HTTPHeaderName::Location));",
        '''            URL next(loader->url(), parsed.httpHeaderField(HTTPHeaderName::Location));
            comparisonEvent("redirect", loader->url(), next, parsed.httpStatusCode(), { });''')


def js_hook(source):
    signature = "    void addMessageToConsole(JSC::MessageSource, JSC::MessageLevel level, const String& message, unsigned line, unsigned, const String& source) final"
    source = insert(source, signature + "\n    {", """    void addMessageToConsole(JSC::MessageSource kind, JSC::MessageLevel level, const String& message, unsigned line, unsigned column, const String& source) final
    {
        if (OR6ComparisonYozoraJavaScript && kind == JSC::MessageSource::JS && level == JSC::MessageLevel::Error) {
            auto url = source.utf8();
            OR6ComparisonYozoraJavaScript(url.data(), line, column);
        }""")
    return insert(source, '#include "config.h"',
        '''#include "config.h"

extern "C" void OR6ComparisonYozoraJavaScript(const char*, unsigned, unsigned) __attribute__((weak_import));''')


def result(*args, **kwargs):
    return subprocess.check_output([str(a) for a in args], text=True, **kwargs)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--ninja", default="ninja")
    parser.add_argument("--ar", default="llvm-ar")
    parser.add_argument("--build", type=Path)
    args = parser.parse_args()
    upstream, output = args.upstream.resolve(), args.output.resolve()
    build = args.build.resolve() if args.build else upstream / "build/core/webcore-probe/armv7"
    if result("git","-C",upstream,"rev-parse","HEAD").strip() != REVISION:
        raise RuntimeError("The comparison is pinned to the tested Yozora revision")
    output.mkdir(parents=True)
    objects = []
    for name, patch in (("YozoraLoaderStrategy.cpp", network_hook), ("YozoraPageClient.cpp", js_hook)):
        original = upstream / "core/core" / name
        staged = output / name
        staged.write_text(patch(original.read_text()))
        target = f"CMakeFiles/YozoraCore.dir{original}.o"
        compile_command = shlex.split(result(args.ninja,"-t","commands",target,cwd=build).splitlines()[-1])
        if compile_command[compile_command.index("-c") + 1] != str(original):
            raise RuntimeError(f"Unexpected compile command for {name}")
        obj = output / (name + ".o")
        compile_command[compile_command.index("-c") + 1] = str(staged)
        compile_command[compile_command.index("-o") + 1] = str(obj)
        if "-MF" in compile_command:
            compile_command[compile_command.index("-MF") + 1] = str(obj) + ".d"
        subprocess.run([*compile_command,"-iquote",str(original.parent)],cwd=build,check=True)
        objects.append(obj)
    original_archive = build / "lib/libYozoraCore.a"
    archive = output / original_archive.name
    shutil.copyfile(original_archive,archive)
    subprocess.run([args.ar,"rs",str(archive),*(str(o) for o in objects)],check=True)
    names = result(args.ar,"t",archive).splitlines()
    if not all(names.count(obj.name) == 1 for obj in objects):
        raise RuntimeError("Trace objects did not replace the original archive members")
    arguments = shlex.split((upstream / "build/armv7/link.rsp").read_text())
    if arguments.count(str(original_archive)) != 1:
        raise RuntimeError("The original engine archive is missing in the linker arguments")
    arguments[arguments.index(str(original_archive))] = str(archive)
    link = output / "link.rsp"
    link.write_text("\n".join(map(shlex.quote,arguments))+"\n")
    fingerprints = {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in [archive,link,*objects]}
    (output / "build.json").write_text(json.dumps({"revision": REVISION, "files": fingerprints}, indent=2)+"\n")
    print(link)


if __name__ == "__main__":
    main()
