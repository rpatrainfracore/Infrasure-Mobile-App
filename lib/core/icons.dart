import 'package:flutter/widgets.dart';

// shortcut: phosphor_flutter 2.1.0's own IconData subclass no longer compiles (IconData is final), so we use only
// its bundled fonts, with codepoints copied from its PhosphorIconsRegular/Bold; switch to its constants once it is fixed.
const _pkg = 'phosphor_flutter', _reg = 'PhosphorRegular', _fill = 'PhosphorFill';

/// App icon names -> Phosphor Regular glyphs. The check is Bold so it reads inside the small radio.
const appIcons = <String, IconData>{
  'home': IconData(0xe2c2, fontFamily: _reg, fontPackage: _pkg), // house
  'search': IconData(0xe30c, fontFamily: _reg, fontPackage: _pkg), // magnifying-glass
  'bell': IconData(0xe0ce, fontFamily: _reg, fontPackage: _pkg), // bell
  'user': IconData(0xe4c2, fontFamily: _reg, fontPackage: _pkg), // user
  'set': IconData(0xe434, fontFamily: _reg, fontPackage: _pkg), // sliders-horizontal
  'tool': IconData(0xe5d4, fontFamily: _reg, fontPackage: _pkg), // wrench
  'users': IconData(0xe4d6, fontFamily: _reg, fontPackage: _pkg), // users
  'cal': IconData(0xe10a, fontFamily: _reg, fontPackage: _pkg), // calendar-blank
  'chat': IconData(0xe15c, fontFamily: _reg, fontPackage: _pkg), // chat
  'r': IconData(0xe13a, fontFamily: _reg, fontPackage: _pkg), // caret-right
  'l': IconData(0xe138, fontFamily: _reg, fontPackage: _pkg), // caret-left
  'card': IconData(0xe1d2, fontFamily: _reg, fontPackage: _pkg), // credit-card
  'bank': IconData(0xe0b4, fontFamily: _reg, fontPackage: _pkg), // bank
  'qr': IconData(0xe3e6, fontFamily: _reg, fontPackage: _pkg), // qr-code
  'copy': IconData(0xe1ca, fontFamily: _reg, fontPackage: _pkg), // copy
  'key': IconData(0xe2d6, fontFamily: _reg, fontPackage: _pkg), // key
  'sync': IconData(0xe094, fontFamily: _reg, fontPackage: _pkg), // arrows-clockwise
  'out': IconData(0xe42a, fontFamily: _reg, fontPackage: _pkg), // sign-out
  'bld': IconData(0xe102, fontFamily: _reg, fontPackage: _pkg), // buildings
  'users3': IconData(0xe68e, fontFamily: _reg, fontPackage: _pkg), // users-three
  'calchk': IconData(0xe712, fontFamily: _reg, fontPackage: _pkg), // calendar-check
  'chksq': IconData(0xe186, fontFamily: _reg, fontPackage: _pkg), // check-square
  'lock': IconData(0xe2fa, fontFamily: _reg, fontPackage: _pkg), // lock
  'hash': IconData(0xe2a2, fontFamily: _reg, fontPackage: _pkg), // hash
  'receipt': IconData(0xe3ec, fontFamily: _reg, fontPackage: _pkg), // receipt
  'receiptx': IconData(0xed40, fontFamily: _reg, fontPackage: _pkg), // receipt-x
  'wait': IconData(0xe2b8, fontFamily: _reg, fontPackage: _pkg), // hourglass-medium
  'eye': IconData(0xe220, fontFamily: _reg, fontPackage: _pkg), // eye
  'eyeoff': IconData(0xe224, fontFamily: _reg, fontPackage: _pkg), // eye-slash
  'shield': IconData(0xe40c, fontFamily: _reg, fontPackage: _pkg), // shield-check
  'finger': IconData(0xe23e, fontFamily: _reg, fontPackage: _pkg), // fingerprint
  'face': IconData(0xebb4, fontFamily: _reg, fontPackage: _pkg), // scan-smiley
  'ok': IconData(0xe182, fontFamily: 'PhosphorBold', fontPackage: _pkg), // check
  // The Community tab and its feed.
  'community': IconData(0xe68e, fontFamily: _reg, fontPackage: _pkg), // users-three
  'like': IconData(0xe48e, fontFamily: _reg, fontPackage: _pkg), // thumbs-up
  'likeon': IconData(0xe48e, fontFamily: _fill, fontPackage: _pkg), // thumbs-up, filled
  'love': IconData(0xe2a8, fontFamily: _reg, fontPackage: _pkg), // heart
  'loveon': IconData(0xe2a8, fontFamily: _fill, fontPackage: _pkg), // heart, filled
  'comment': IconData(0xe168, fontFamily: _reg, fontPackage: _pkg), // chat-circle
  'imgx': IconData(0xe7a8, fontFamily: _reg, fontPackage: _pkg), // image-broken
  'close': IconData(0xe4f6, fontFamily: _reg, fontPackage: _pkg), // x
  'send': IconData(0xe398, fontFamily: _reg, fontPackage: _pkg), // paper-plane-tilt
  'clock': IconData(0xe19a, fontFamily: _reg, fontPackage: _pkg), // clock
  'pin': IconData(0xe316, fontFamily: _reg, fontPackage: _pkg), // map-pin
  'megaphone': IconData(0xe324, fontFamily: _reg, fontPackage: _pkg), // megaphone
  'quote': IconData(0xe660, fontFamily: _fill, fontPackage: _pkg), // quotes, filled
  'warn': IconData(0xe4e0, fontFamily: _reg, fontPackage: _pkg), // warning
  'news': IconData(0xe344, fontFamily: _reg, fontPackage: _pkg), // newspaper
  'plus': IconData(0xe3d4, fontFamily: _reg, fontPackage: _pkg), // plus
  'camera': IconData(0xe10e, fontFamily: _reg, fontPackage: _pkg), // camera
  'image': IconData(0xe2ca, fontFamily: _reg, fontPackage: _pkg), // image
  'info': IconData(0xe2ce, fontFamily: _reg, fontPackage: _pkg), // info
  'phone': IconData(0xe3b8, fontFamily: _reg, fontPackage: _pkg), // phone
  'mail': IconData(0xe218, fontFamily: _reg, fontPackage: _pkg), // envelope-simple
  'pdf': IconData(0xe702, fontFamily: _reg, fontPackage: _pkg), // file-pdf
  'download': IconData(0xe20a, fontFamily: _reg, fontPackage: _pkg), // download
  'noentry': IconData(0xe3de, fontFamily: _reg, fontPackage: _pkg), // prohibit
};

/// Full-colour brand marks from the SSO buttons.
const googleSvg =
    '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path fill="#4285F4" d="M23.5 12.27c0-.85-.08-1.67-.22-2.45H12v4.64h6.45a5.5 5.5 0 0 1-2.39 3.61v3h3.87c2.27-2.09 3.57-5.17 3.57-8.8z"/><path fill="#34A853" d="M12 24c3.24 0 5.96-1.07 7.94-2.91l-3.87-3c-1.07.72-2.45 1.15-4.07 1.15-3.13 0-5.78-2.11-6.73-4.96H1.27v3.1A12 12 0 0 0 12 24z"/><path fill="#FBBC05" d="M5.27 14.28a7.2 7.2 0 0 1 0-4.56v-3.1H1.27a12 12 0 0 0 0 10.76l4-3.1z"/><path fill="#EA4335" d="M12 4.75c1.76 0 3.35.61 4.6 1.8l3.43-3.43A11.5 11.5 0 0 0 12 0 12 12 0 0 0 1.27 6.62l4 3.1C6.22 6.86 8.87 4.75 12 4.75z"/></svg>';

const microsoftSvg =
    '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path fill="#F25022" d="M1 1h10.5v10.5H1z"/><path fill="#7FBA00" d="M12.5 1H23v10.5H12.5z"/><path fill="#00A4EF" d="M1 12.5h10.5V23H1z"/><path fill="#FFB900" d="M12.5 12.5H23V23H12.5z"/></svg>';

/// Card network marks (their own colours, like the Google and Microsoft logos).
const mastercardSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 38 24"><circle cx="15" cy="12" r="9" fill="#EB001B"/><circle cx="23" cy="12" r="9" fill="#F79E1B"/><path d="M19 4.9a9 9 0 0 1 0 14.2a9 9 0 0 1 0-14.2z" fill="#FF5F00"/></svg>';
const visaInk = Color(0xFF1A1F71), rupayInk = Color(0xFF1B3281), amexBlue = Color(0xFF2E77BC);
