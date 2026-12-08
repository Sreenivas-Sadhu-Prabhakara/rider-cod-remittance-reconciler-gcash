import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/book.dart';

/// Reads and writes the whole book as one JSON document on the phone.
///
/// A small fleet's parcels and sheets are a few hundred records; a database
/// engine would be more moving parts for nothing. No server, no sync: nothing
/// in this class opens a socket.
class BookRepository {
  BookRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a phone that would not hand over storage. The app still runs and
  /// still adds up; it says it cannot keep anything.
  BookRepository.unavailable() : _prefs = null;

  static const String storageKey = 'codremit.book.v1';

  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  /// Set when the stored book could not be read, so the UI can warn instead
  /// of silently starting empty. The unreadable copy is kept under
  /// [storageKey]`.unreadable` and is never overwritten by [load].
  String? loadError;

  AppBook load() {
    final raw = _prefs?.getString(storageKey);
    if (raw == null || raw.isEmpty) return AppBook.empty;
    try {
      return AppBook.fromJson(jsonDecode(raw));
    } on FormatException catch (e) {
      loadError = 'The saved book could not be read (${e.message}).';
      _prefs?.setString('$storageKey.unreadable', raw);
      return AppBook.empty;
    }
  }

  Future<bool> save(AppBook book) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(storageKey, jsonEncode(book.toJson()));
  }
}
