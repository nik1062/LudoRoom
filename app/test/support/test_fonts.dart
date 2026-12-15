import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the fonts the app actually ships.
///
/// Widget tests otherwise draw every glyph as a square of the font size, which
/// makes a 320dp phone look a lot narrower than it is and produces overflow
/// errors that no real device would show. Loading Poppins gives the layout
/// tests the same metrics the APK uses.
Future<void> loadAppFonts() async {
  final List<String> assets = <String>[
    'assets/fonts/Poppins-Regular.ttf',
    'assets/fonts/Poppins-Medium.ttf',
    'assets/fonts/Poppins-SemiBold.ttf',
    'assets/fonts/Poppins-Bold.ttf',
    'assets/fonts/Poppins-ExtraBold.ttf',
  ];
  try {
    final FontLoader loader = FontLoader('Poppins');
    for (final String asset in assets) {
      loader.addFont(rootBundle.load(asset));
    }
    await loader.load();
  } catch (error) {
    // A missing asset should not hide the layout result; the fallback font is
    // simply wider, which makes the assertions stricter, never looser.
    debugPrint('Could not load bundled fonts in the test: $error');
  }
}
