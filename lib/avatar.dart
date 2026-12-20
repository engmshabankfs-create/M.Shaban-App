import 'dart:convert';

import 'package:flutter/widgets.dart';

/// The account picture is either the provider's address or his own picked one,
/// which is carried as a base64 data URL so it survives a restart with no
/// upload. One place decides which image provider draws it.
const String kAvatarDataPrefix = 'data:image';

ImageProvider<Object>? avatarImage(String? photo) {
  if (photo == null || photo.isEmpty) return null;
  if (photo.startsWith(kAvatarDataPrefix)) {
    final comma = photo.indexOf(',');
    if (comma < 0) return null;
    try {
      return MemoryImage(base64Decode(photo.substring(comma + 1)));
    } catch (_) {
      return null;
    }
  }
  return NetworkImage(photo);
}
