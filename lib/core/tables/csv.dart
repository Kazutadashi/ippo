// SPDX-License-Identifier: GPL-3.0-or-later

/// Reading and writing CSV, as RFC 4180 describes it: commas between
/// fields, one record per line, and a field in double quotes when it
/// holds a comma, a quote or a line break (a quote inside is doubled).
/// Every spreadsheet and analysis tool reads this.
///
/// Written here by hand rather than taken from a library: it is short,
/// and every rule of it can be read below.
library;

/// The records of the CSV [text], each a list of its fields as text.
///
/// Accepts line ends of `\n` or `\r\n`, quoted fields across lines, and
/// a missing line end after the last record. Blank lines are skipped.
List<List<String>> parseCsv(String text) {
  final records = <List<String>>[];
  var record = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  // Whether the current record has anything yet, so a blank line is not
  // read as a record of one empty field.
  var started = false;

  void endField() {
    record.add(field.toString());
    field.clear();
  }

  void endRecord() {
    if (started) {
      endField();
      records.add(record);
    }
    record = <String>[];
    started = false;
  }

  for (var index = 0; index < text.length; index++) {
    final char = text[index];
    if (inQuotes) {
      if (char == '"') {
        // A doubled quote is one quote; a single one ends the quotes.
        if (index + 1 < text.length && text[index + 1] == '"') {
          field.write('"');
          index++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(char);
      }
      continue;
    }
    switch (char) {
      case '"':
        inQuotes = true;
        started = true;
      case ',':
        endField();
        started = true;
      case '\r':
        // Part of a \r\n line end: the \n ends the record.
        break;
      case '\n':
        endRecord();
      default:
        field.write(char);
        started = true;
    }
  }
  endRecord();
  return records;
}

/// The CSV text of [records]: fields joined by commas, records ending in
/// `\n`, and a field quoted only when it must be.
String formatCsv(List<List<String>> records) {
  final text = StringBuffer();
  for (final record in records) {
    text.writeln(record.map(_quoteIfNeeded).join(','));
  }
  return text.toString();
}

/// [field] as it goes into a CSV line.
String _quoteIfNeeded(String field) {
  final needsQuotes =
      field.contains(',') ||
      field.contains('"') ||
      field.contains('\n') ||
      field.contains('\r');
  return needsQuotes ? '"${field.replaceAll('"', '""')}"' : field;
}
