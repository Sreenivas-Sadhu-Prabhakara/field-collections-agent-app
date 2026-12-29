import 'package:flutter/foundation.dart';

import '../domain/book.dart';
import 'book_repository.dart';

/// Holds the book on screen. Every change is saved to the phone first, and
/// only once the save succeeds does the screen show it: an entry that was
/// not stored is never shown as recorded.
class BookStore extends ChangeNotifier {
  BookStore(this._repo, {DateTime Function()? clock}) : clock = clock ?? DateTime.now {
    final r = _repo.load();
    _book = r.book ?? Book();
    damaged = r.damaged;
    damagedProblem = r.problem;
  }

  final BookRepository _repo;

  /// The time source. "Now" is read at the moment of each entry, never cached.
  final DateTime Function() clock;

  late Book _book;
  Book get book => _book;

  /// Set when the stored record could not be read. While set, nothing can be
  /// written, so the damaged data cannot be overwritten by accident.
  String? damaged;
  String? damagedProblem;

  bool get isPersistent => _repo.isPersistent;

  int _seq = 0;
  String newId() => 'e${clock().microsecondsSinceEpoch.toRadixString(36)}${(++_seq).toRadixString(36)}';

  /// Applies one write. Returns null when it was saved, or the sentence to
  /// show when the book refused it or the phone would not store it.
  Future<String?> apply(Book Function(Book b, String id, DateTime now) op) async {
    if (damaged != null) return 'The saved record could not be read. Resolve that in Settings first.';
    final Book next;
    try {
      next = op(_book, newId(), clock());
    } on Refusal catch (r) {
      return r.message;
    }
    if (!await _repo.save(next)) {
      return 'This phone would not store the entry, so it was NOT recorded. Try again; '
          'if it keeps failing, free some storage.';
    }
    _book = next;
    notifyListeners();
    return null;
  }

  Future<bool> setAsideDamaged() async {
    final raw = damaged;
    if (raw == null) return true;
    final fresh = Book(seqFloor: Book.highestSeqIn(raw));
    if (!await _repo.setAsideDamaged(raw, clock(), fresh)) return false;
    damaged = null;
    damagedProblem = null;
    _book = fresh;
    notifyListeners();
    return true;
  }
}
