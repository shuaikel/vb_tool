import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:api_mapping_cli/api_mapping_cli.dart' as api_mapping;
import 'package:archive/archive.dart' as archive;
import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';
import 'package:path/path.dart' as path;
import 'package:xml/xml.dart' as xml;
import 'src/domestic_tts_catalog.dart';
import 'src/domestic_tts_service.dart';
import 'src/web_deploy_service.dart';
import 'src/cppet_release_service.dart';

part 'src/api_mapping_page.dart';
part 'src/api_mapping_help_page.dart';
part 'src/api_mapping_service.dart';
part 'src/apple_sku_lookup_page.dart';
part 'src/apple_sku_lookup_service.dart';
part 'src/app_shell.dart';
part 'src/asr_page.dart';
part 'src/configurator_ipa_extract_page.dart';
part 'src/configurator_ipa_extract_service.dart';
part 'src/gemini_tts_page.dart';
part 'src/gemini_tts_service.dart';
part 'src/domestic_tts_page.dart';
part 'src/domestic_tts_voice_picker.dart';
part 'src/home_page.dart';
part 'src/image_deskew_page.dart';
part 'src/image_deskew_service.dart';
part 'src/ipa_install_page.dart';
part 'src/ipa_install_service.dart';
part 'src/ios_ocr_page.dart';
part 'src/ios_ocr_service.dart';
part 'src/models.dart';
part 'src/shared_widgets.dart';
part 'src/system_tts_service.dart';
part 'src/tts_page.dart';
part 'src/tts_service.dart';
part 'src/utils.dart';
part 'src/video_blur_overlay_page.dart';
part 'src/video_blur_overlay_service.dart';
part 'src/release_visuals.dart';
part 'src/web_deploy_page.dart';
part 'src/web_rollback_page.dart';
part 'src/cppet_release_page.dart';

void main() {
  ErrorWidget.builder = (details) => _ReadableFlutterError(details: details);
  runApp(const XwToolApp());
}
