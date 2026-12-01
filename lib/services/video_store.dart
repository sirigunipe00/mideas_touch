import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/supabase/supabase_config.dart';
import '../data/supabase/supabase_errors.dart';

/// Downloads and caches template videos from Supabase Storage (`app-assets`).
///
/// Downloading through the Supabase client keeps the app's DNS workaround
/// active and caches each video on disk so it is only fetched once.
class VideoStore {
  VideoStore._();

  static final Map<String, Future<File?>> _pending = {};

  /// Public HTTP URL for [path] (used on web where `File` is unavailable).
  static String publicUrl(String path) =>
      '${SupabaseConfig.url}/storage/v1/object/public/'
      '${SupabaseConfig.assetsBucket}/$path';

  /// Returns a cached local [File] for [path], downloading it on first use.
  static Future<File?> fileFor(String path) {
    if (kIsWeb || path.isEmpty) return Future.value(null);
    return _pending.putIfAbsent(path, () => _load(path)).then((file) {
      if (file == null) _pending.remove(path);
      return file;
    });
  }

  static Future<File?> _cacheFile(String path) async {
    try {
      final dir = await getTemporaryDirectory();
      final folder = Directory('${dir.path}/catalog_videos');
      if (!await folder.exists()) await folder.create(recursive: true);
      final safe = path.replaceAll(RegExp(r'[^\w.\-]'), '_');
      return File('${folder.path}/$safe');
    } catch (_) {
      return null;
    }
  }

  static Future<File?> _load(String path) async {
    final target = await _cacheFile(path);
    if (target == null) return null;
    try {
      if (await target.exists() && await target.length() > 0) {
        return target;
      }
    } catch (_) {}

    if (!SupabaseConfig.isConfigured) return null;
    final client = Supabase.instance.client;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final bytes = await client.storage
            .from(SupabaseConfig.assetsBucket)
            .download(path);
        if (bytes.isEmpty) return null;
        final tmp = File('${target.path}.part');
        await tmp.writeAsBytes(bytes, flush: true);
        await tmp.rename(target.path);
        return target;
      } catch (e) {
        logBackendError('download video $path', e);
        if (attempt == 2) return null;
        await Future<void>.delayed(Duration(milliseconds: 500 * (attempt + 1)));
      }
    }
    return null;
  }
}
