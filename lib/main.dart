import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

part 'src/app_shell.dart';
part 'src/asr_page.dart';
part 'src/gemini_tts_page.dart';
part 'src/gemini_tts_service.dart';
part 'src/home_page.dart';
part 'src/ipa_install_page.dart';
part 'src/ipa_install_service.dart';
part 'src/models.dart';
part 'src/shared_widgets.dart';
part 'src/system_tts_service.dart';
part 'src/tts_page.dart';
part 'src/tts_service.dart';
part 'src/utils.dart';

void main() {
  runApp(const XwToolApp());
}
