import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/book.dart';

/// What opening the stored book found.
class LoadResult {
  LoadResult.empty() : book = Book(), damaged = null, problem = null;
  LoadResult.ok(Book this.book) : damaged = null, problem = null;
  LoadResult.damaged(String this.damaged, String this.problem) : book = null;

  final Book? book;

  /// The raw stored text that could not be read, kept so it can be copied out.
  final String? damaged;
  final String? problem;
}

/// The whole book as one JSON document in the app's private storage on this
/// phone. No server, no sync: nothing here opens a socket.
///
/// Readable by: this app; anyone who can unlock and use this phone; and on
/// Android 12+ a device-to-device transfer to a new phone (the manifest
/// switches off cloud backup only).
class BookRepository {
  BookRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a phone that would not give the app storage: the app runs and says
  /// every save failed.
  BookRepository.unavailable() : _prefs = null;

  static const String key = 'field_collections.book.v1';
  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  /// A missing document is a new phone. A present but unreadable one is
  /// reported as damaged, never opened as an empty book.
  LoadResult load() {
    final raw = _prefs?.getString(key);
    if (raw == null) return LoadResult.empty();
    if (raw.trim().isEmpty) return LoadResult.damaged(raw, 'The saved record is empty.');
    try {
      return LoadResult.ok(Book.fromJson(jsonDecode(raw)));
    } on FormatException catch (e) {
      return LoadResult.damaged(raw, e.message);
    }
  }

  Future<bool> save(Book book) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    try {
      return await prefs.setString(key, jsonEncode(book.toJson()));
    } on Exception {
      return false;
    }
  }

  /// Moves damaged data aside under its own key (kept, not deleted) and
  /// stores [fresh] in its place, so the agent can start a new record
  /// without losing it.
  Future<bool> setAsideDamaged(String raw, DateTime now, Book fresh) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    final ok = await prefs.setString('$key.damaged.${now.millisecondsSinceEpoch}', raw);
    return ok && await save(fresh);
  }
}
