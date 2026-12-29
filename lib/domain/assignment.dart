import 'geo.dart';
import 'money.dart';

/// Case, spaces and punctuation removed, so "AC-101", "ac 101" and "AC101"
/// are one account and "A. Rao" / "a rao" one name.
String normKey(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// One account the office assigned to the agent for one day, with what is due
/// from it that day.
class Account {
  const Account({
    required this.id,
    required this.name,
    required this.dueMinor,
    this.phone = '',
    this.address = '',
    this.lat,
    this.lng,
  });

  final String id;
  final String name;
  final int dueMinor;
  final String phone;
  final String address;
  final double? lat;
  final double? lng;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'dueMinor': dueMinor,
    'phone': phone,
    'address': address,
    'lat': lat,
    'lng': lng,
  };

  static Account fromJson(Map<String, Object?> j) => Account(
    id: j['id'] as String,
    name: j['name'] as String,
    dueMinor: j['dueMinor'] as int,
    phone: j['phone'] as String? ?? '',
    address: j['address'] as String? ?? '',
    lat: (j['lat'] as num?)?.toDouble(),
    lng: (j['lng'] as num?)?.toDouble(),
  );
}

/// The result of reading the office's list. [errors] refuse the whole list:
/// a list that loads half its rows would show the agent a smaller day than
/// the office assigned. [warnings] are shown but do not block.
class ListParse {
  ListParse(this.accounts, this.errors, this.warnings);
  final List<Account> accounts;
  final List<String> errors;
  final List<String> warnings;
  bool get isOk => errors.isEmpty && accounts.isNotEmpty;
}

/// Splits one CSV line, honouring double quotes ("Rao, Asha").
List<String>? splitCsvLine(String line) {
  final out = <String>[];
  final cur = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < line.length && line[i + 1] == '"') {
          cur.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cur.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      out.add(cur.toString().trim());
      cur.clear();
    } else {
      cur.write(c);
    }
  }
  if (quoted) return null;
  out.add(cur.toString().trim());
  return out;
}

const List<String> listColumns = ['account_id', 'name', 'due', 'phone', 'address', 'lat', 'lng'];

/// Reads the day's list: a header row naming at least `account_id`, `name`
/// and `due`, in any order, then one account per row.
ListParse parseAccountList(String text) {
  final errors = <String>[];
  final warnings = <String>[];
  final accounts = <Account>[];
  final lines = text.replaceAll('\r\n', '\n').split('\n');
  var headerAt = lines.indexWhere((l) => l.trim().isNotEmpty);
  if (headerAt < 0) return ListParse([], ['The list is empty.'], []);
  final header = splitCsvLine(lines[headerAt].replaceFirst('\uFEFF', ''));
  final col = <String, int>{};
  for (var i = 0; i < (header ?? const []).length; i++) {
    col[header![i].toLowerCase().replaceAll(' ', '_')] = i;
  }
  for (final need in ['account_id', 'name', 'due']) {
    if (!col.containsKey(need)) {
      errors.add('The first line must name the columns; “$need” is missing. '
          'Expected: ${listColumns.join(',')}');
    }
  }
  if (errors.isNotEmpty) return ListParse([], errors, warnings);

  final seenId = <String, int>{};
  final seenName = <String, (int, String)>{};
  for (var n = headerAt + 1; n < lines.length; n++) {
    final line = lines[n];
    if (line.trim().isEmpty) continue;
    final no = n + 1;
    final cells = splitCsvLine(line);
    if (cells == null) {
      errors.add('Line $no: a quote is opened and never closed.');
      continue;
    }
    // An unquoted 1,250 splits into two cells and would load as a due of 1.
    if (cells.length > header!.length) {
      errors.add('Line $no has ${cells.length} values but the first line names ${header.length} columns. '
          'Put an amount with a comma in quotes, like "1,250", or remove the extra comma.');
      continue;
    }
    String cell(String k) => col[k] != null && col[k]! < cells.length ? cells[col[k]!] : '';
    final id = cell('account_id');
    final name = cell('name');
    if (id.isEmpty) errors.add('Line $no: no account_id.');
    if (name.isEmpty) errors.add('Line $no: no name.');
    final due = parseAmount(cell('due'));
    if (!due.isOk) errors.add('Line $no (${id.isEmpty ? 'no id' : id}): due ${due.error}');
    double? lat, lng;
    final latText = cell('lat'), lngText = cell('lng');
    if (latText.isNotEmpty || lngText.isNotEmpty) {
      lat = double.tryParse(latText);
      lng = double.tryParse(lngText);
      if (lat == null || lng == null || !isValidCoordinate(lat, lng)) {
        errors.add('Line $no: lat/lng “$latText, $lngText” is not a location.');
      }
    }
    if (id.isNotEmpty) {
      final k = normKey(id);
      if (seenId.containsKey(k)) {
        errors.add('Line $no: account “$id” is already on line ${seenId[k]} '
            '(ids are matched ignoring case, spaces and punctuation).');
      } else {
        seenId[k] = no;
      }
    }
    if (name.isNotEmpty) {
      final k = normKey(name);
      final prev = seenName[k];
      if (prev != null) {
        warnings.add('Line $no: “$name” looks like line ${prev.$1} (“${prev.$2}”) '
            'under another account id. Check they are two different people.');
      } else {
        seenName[k] = (no, name);
      }
    }
    if (id.isNotEmpty && name.isNotEmpty && due.isOk && (latText.isEmpty && lngText.isEmpty || lat != null && lng != null)) {
      accounts.add(Account(
        id: id,
        name: name,
        dueMinor: due.minor!,
        phone: cell('phone'),
        address: cell('address'),
        lat: lat,
        lng: lng,
      ));
    }
  }
  if (errors.isEmpty && accounts.isEmpty) errors.add('The list has a header but no accounts.');
  return ListParse(errors.isEmpty ? accounts : [], errors, warnings);
}
