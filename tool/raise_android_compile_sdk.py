#!/usr/bin/env python3
"""Raise plugin compileSdk values in a generated Flutter android/ project.

file_picker hardcodes compileSdk 34. Flutter stable and
flutter_plugin_android_lifecycle compile against API 36+, and AGP then
rejects the release build while checking AAR metadata. The android/ folder
is created by `flutter create` and is not committed, so this patch is applied
to whichever Gradle files that command produced.
"""
import sys
from pathlib import Path

MIN_SDK = 36

KTS = f"""
// file_picker pins compileSdk 34; Flutter plugins require API {MIN_SDK}+.
fun Project.raiseCompileSdk() {{
    val androidExt = extensions.findByName("android") ?: return
    val getter = androidExt.javaClass.methods.firstOrNull {{ method ->
        (method.name == "getCompileSdk" || method.name == "getCompileSdkVersion") &&
            method.parameterTypes.isEmpty()
    }} ?: return
    val setter = androidExt.javaClass.methods.firstOrNull {{ method ->
        (method.name == "setCompileSdk" || method.name == "setCompileSdkVersion") &&
            method.parameterTypes.size == 1 &&
            (method.parameterTypes[0] == Int::class.javaPrimitiveType ||
                method.parameterTypes[0] == Integer::class.java)
    }} ?: return
    val current = when (val value = getter.invoke(androidExt)) {{
        is Int -> value
        is String -> value.toIntOrNull() ?: 0
        else -> 0
    }}
    if (current < {MIN_SDK}) setter.invoke(androidExt, {MIN_SDK})
}}

subprojects {{
    if (state.executed) raiseCompileSdk() else afterEvaluate {{ raiseCompileSdk() }}
}}
"""

GROOVY = f"""
// file_picker pins compileSdk 34; Flutter plugins require API {MIN_SDK}+.
subprojects {{ sub ->
    def raiseCompileSdk = {{
        def androidExt = sub.extensions.findByName("android")
        if (androidExt == null) return
        def current = 0
        try {{
            def value = androidExt.compileSdk
            if (value instanceof Number) current = value.intValue()
        }} catch (ignored) {{
        }}
        if (current < {MIN_SDK}) androidExt.compileSdk = {MIN_SDK}
    }}
    if (sub.state.executed) raiseCompileSdk() else sub.afterEvaluate {{ raiseCompileSdk() }}
}}
"""


def insert(text: str, snippet: str) -> str:
    if "raiseCompileSdk" in text:
        return text
    stripped = text.lstrip()
    if stripped.startswith("plugins"):
        depth = 0
        started = False
        for index, char in enumerate(text):
            if char == "{":
                depth += 1
                started = True
            elif char == "}":
                depth -= 1
                if started and depth == 0:
                    return text[: index + 1] + "\n" + snippet + text[index + 1 :]
    return snippet + "\n" + text


def main() -> int:
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("android")
    patched = False
    for name, snippet in (("build.gradle.kts", KTS), ("build.gradle", GROOVY)):
        path = root / name
        if not path.is_file():
            continue
        path.write_text(insert(path.read_text(encoding="utf-8"), snippet), encoding="utf-8")
        print(f"patched {path}")
        patched = True
    if not patched:
        print(f"android Gradle build file not found under {root}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
