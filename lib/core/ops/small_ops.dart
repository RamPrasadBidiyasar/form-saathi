import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

// ------------------------------------------------------------------ age

class AgeResult {
  const AgeResult(this.years, this.months, this.days, this.totalDays);
  final int years, months, days, totalDays;
}

/// Age on [asOf] in completed years, months and days.
/// Uses calendar dates only (no time zones), so 29 Feb and month ends behave.
AgeResult ageOn(DateTime dob, DateTime asOf) {
  final a = DateTime.utc(dob.year, dob.month, dob.day);
  final b = DateTime.utc(asOf.year, asOf.month, asOf.day);
  if (b.isBefore(a)) return const AgeResult(0, 0, 0, 0);
  var y = b.year - a.year, m = b.month - a.month, d = b.day - a.day;
  if (d < 0) {
    m -= 1;
    // Days in the month before asOf's month.
    d += DateTime.utc(b.year, b.month, 0).day;
  }
  if (m < 0) {
    y -= 1;
    m += 12;
  }
  return AgeResult(y, m, d, b.difference(a).inDays);
}

// ------------------------------------------------------------------ upi

/// Builds a UPI payment link (the text inside a payment QR).
String upiUri({required String vpa, String name = '', double? amount, String note = ''}) {
  final q = <String, String>{'pa': vpa.trim()};
  if (name.trim().isNotEmpty) q['pn'] = name.trim();
  if (amount != null && amount > 0) q['am'] = amount.toStringAsFixed(2);
  q['cu'] = 'INR';
  if (note.trim().isNotEmpty) q['tn'] = note.trim();
  return 'upi://pay?${q.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&')}';
}

bool isValidVpa(String v) => RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z][a-zA-Z0-9.\-]{1,64}$').hasMatch(v.trim());

String wifiQr({required String ssid, String password = '', String security = 'WPA'}) {
  String esc(String s) => s.replaceAllMapped(RegExp(r'([\\;,:"])'), (m) => '\\${m[1]}');
  final t = password.isEmpty ? 'nopass' : security;
  return 'WIFI:T:$t;S:${esc(ssid)};P:${esc(password)};;';
}

// ------------------------------------------------------------------ docx

/// Builds a minimal .docx with one paragraph per line and a page break
/// between pages. Opens in Word, LibreOffice and Google Docs.
Uint8List buildDocx(List<String> pages) {
  String esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
  const font = '<w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Nirmala UI"/><w:sz w:val="24"/><w:szCs w:val="24"/></w:rPr>';
  final body = StringBuffer();
  for (var i = 0; i < pages.length; i++) {
    for (final line in pages[i].replaceAll('\r\n', '\n').split('\n')) {
      body.write('<w:p><w:r>$font<w:t xml:space="preserve">${esc(line)}</w:t></w:r></w:p>');
    }
    if (i < pages.length - 1) body.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
  }
  final doc =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:body>$body<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="708" w:footer="708" w:gutter="0"/>'
      '</w:sectPr></w:body></w:document>';
  const types =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '</Types>';
  const rels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '</Relationships>';
  final a = Archive()
    ..add(ArchiveFile.bytes('[Content_Types].xml', utf8.encode(types)))
    ..add(ArchiveFile.bytes('_rels/.rels', utf8.encode(rels)))
    ..add(ArchiveFile.bytes('word/document.xml', utf8.encode(doc)));
  return Uint8List.fromList(ZipEncoder().encode(a));
}

// ------------------------------------------------------------------ csv

String toCsv(List<List<Object?>> rows) {
  String cell(Object? v) {
    final s = v?.toString() ?? '';
    return RegExp(r'[",\n\r]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  // BOM so Excel opens Hindi text correctly.
  return '﻿${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
}

// ------------------------------------------------------------------ pages

/// Parses "1-3, 5, 8-" style page lists into 1-based page numbers.
/// Returns null if the text is not a valid list.
Set<int>? parsePageRanges(String text, int pageCount) {
  final out = <int>{};
  final parts = text.split(RegExp(r'[,\s]+')).where((s) => s.isNotEmpty);
  if (parts.isEmpty) return null;
  for (final part in parts) {
    final m = RegExp(r'^(\d*)\s*[-–]\s*(\d*)$').firstMatch(part);
    if (m != null) {
      final a = m[1]!.isEmpty ? 1 : int.parse(m[1]!);
      final b = m[2]!.isEmpty ? pageCount : int.parse(m[2]!);
      if (a < 1 || b < a || b > pageCount) return null;
      for (var i = a; i <= b; i++) {
        out.add(i);
      }
    } else {
      final n = int.tryParse(part);
      if (n == null || n < 1 || n > pageCount) return null;
      out.add(n);
    }
  }
  return out;
}
