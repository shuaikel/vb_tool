#!/usr/bin/env python3
"""Compile the production Swift encoder and run its native color regressions.

Requires a built libwebp.framework from this project's macOS build, or
XW_WEBP_FRAMEWORK_DIR pointing to the directory containing that framework.
--build-only DIR leaves a probe in DIR for Dart integration tests to call via
XW_WEBP_NATIVE_PROBE. No application, signing, or distribution build is started.
"""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def build_probe(directory):
    configured = os.environ.get("XW_WEBP_FRAMEWORK_DIR")
    candidates = ([Path(configured) / "libwebp.framework"] if configured else
                  (ROOT / "build").rglob("libwebp.framework"))
    framework = next((p for p in candidates if
                      (p / "Modules/module.modulemap").is_file() and
                      (p / "libwebp").is_file()), None)
    if framework is None:
        raise RuntimeError("Build the macOS app/libwebp first, or set XW_WEBP_FRAMEWORK_DIR.")
    source = (ROOT / "macos/Runner/MainFlutterWindow.swift").read_text()
    # Compile the actual production implementation, without Flutter's window or
    # channel setup. The assertions and fixtures live solely in the test harness.
    encoder = source[source.index("private enum WebPImageEncoderError"):
                     source.index("private enum VisionOcrChannel")]
    harness = (ROOT / "test/native/webp_encoder_test.swift").read_text()
    combined = directory / "main.swift"
    combined.write_text("import Foundation\nimport CoreGraphics\nimport ImageIO\nimport libwebp\n" +
                        encoder + "\n" + harness)
    binary = directory / "webp_encoder_probe"
    subprocess.run(["/usr/bin/xcrun", "swiftc", "-O", str(combined),
                    "-F", str(framework.parent), "-framework", "libwebp",
                    "-Xlinker", "-rpath", "-Xlinker", str(framework.parent),
                    "-o", str(binary)], check=True)
    return binary


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--build-only", type=Path)
    args = parser.parse_args()
    if args.build_only:
        args.build_only.mkdir(parents=True, exist_ok=True)
        print(build_probe(args.build_only))
    else:
        with tempfile.TemporaryDirectory(prefix="xw-webp-native-") as temporary:
            subprocess.run([str(build_probe(Path(temporary)))], check=True)
