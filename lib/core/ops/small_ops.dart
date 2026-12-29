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

// ------------------------------------------------------------------ qr

String wifiQr({required String ssid, String password = '', String security = 'WPA'}) {
  String esc(String s) => s.replaceAllMapped(RegExp(r'([\\;,:"])'), (m) => '\\${m[1]}');
  final t = password.isEmpty ? 'nopass' : security;
  return 'WIFI:T:$t;S:${esc(ssid)};P:${esc(password)};;';
}

// ------------------------------------------------------------------ docx

/// Builds a minimal .docx with one paragraph per line and a page break
/// between pages.
Uint8List buildDocx(List<String> pages) => buildRichDocx([
  for (var i = 0; i < pages.length; i++) ...[
    for (final line in pages[i].replaceAll('\r\n', '\n').split('\n')) DocPara(line),
    if (i < pages.length - 1) const DocPageBreak(),
  ],
]);

/// A piece of a Word document.
sealed class DocBlock {
  const DocBlock();
}

class DocPara extends DocBlock {
  const DocPara(this.text, {this.bold = false, this.center = false, this.size = 12, this.spaceAfter = 0, this.right = false});
  final String text;
  final bool bold, center, right;

  /// Points.
  final double size;

  /// Points of space after the paragraph.
  final double spaceAfter;
}

class DocTable extends DocBlock {
  const DocTable(this.rows, {this.widths, this.headerRows = 1});
  final List<List<String>> rows;

  /// Column widths as fractions of the text width.
  final List<double>? widths;
  final int headerRows;
}

/// One line with text at both ends, such as the two places to sign.
class DocEnds extends DocBlock {
  const DocEnds(this.left, this.right, {this.half = false});
  final String left;
  final String right;

  /// Start [right] at the middle of the page, for two columns of blanks.
  final bool half;
}

class DocPageBreak extends DocBlock {
  const DocPageBreak();
}

/// Builds a .docx from paragraphs and tables. Hindi uses Nirmala UI, which
/// every Windows has, so the file opens right in Word without extra fonts.
Uint8List buildRichDocx(List<DocBlock> blocks) {
  String esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
  String run(String text, {bool bold = false, double size = 12}) {
    final hs = (size * 2).round();
    return '<w:r><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Nirmala UI"/>${bold ? '<w:b/><w:bCs/>' : ''}'
        '<w:sz w:val="$hs"/><w:szCs w:val="$hs"/></w:rPr><w:t xml:space="preserve">${esc(text)}</w:t></w:r>';
  }

  String para(DocPara p) {
    final jc = p.center ? '<w:jc w:val="center"/>' : (p.right ? '<w:jc w:val="right"/>' : '');
    return '<w:p><w:pPr><w:spacing w:after="${(p.spaceAfter * 20).round()}" w:line="300" w:lineRule="auto"/>$jc</w:pPr>'
        '${run(p.text, bold: p.bold, size: p.size)}</w:p>';
  }

  const textWidth = 11906 - 1134 * 2; // A4 minus margins, in twentieths of a point
  final body = StringBuffer();
  for (final b in blocks) {
    switch (b) {
      case DocPara():
        body.write(para(b));
      case DocPageBreak():
        body.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
      case DocEnds():
        body.write(
          '<w:p><w:pPr><w:tabs><w:tab w:val="${b.half ? 'left' : 'right'}" w:pos="${b.half ? textWidth ~/ 2 : textWidth}"/></w:tabs></w:pPr>'
          '${run(b.left, size: 11)}<w:r><w:tab/></w:r>${run(b.right, size: 11)}</w:p>',
        );
      case DocTable():
        final cols = b.rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
        final widths = [for (var i = 0; i < cols; i++) ((b.widths != null && i < b.widths!.length ? b.widths![i] : 1 / cols) * textWidth).round()];
        const border =
            '<w:top w:val="single" w:sz="6" w:color="000000"/><w:left w:val="single" w:sz="6" w:color="000000"/>'
            '<w:bottom w:val="single" w:sz="6" w:color="000000"/><w:right w:val="single" w:sz="6" w:color="000000"/>'
            '<w:insideH w:val="single" w:sz="6" w:color="000000"/><w:insideV w:val="single" w:sz="6" w:color="000000"/>';
        body.write(
          '<w:tbl><w:tblPr><w:tblW w:w="$textWidth" w:type="dxa"/><w:tblBorders>$border</w:tblBorders><w:tblLayout w:type="fixed"/>'
          '<w:tblCellMar><w:left w:w="80" w:type="dxa"/><w:right w:w="80" w:type="dxa"/></w:tblCellMar></w:tblPr><w:tblGrid>',
        );
        for (final w in widths) {
          body.write('<w:gridCol w:w="$w"/>');
        }
        body.write('</w:tblGrid>');
        for (final (ri, r) in b.rows.indexed) {
          // Empty rows are for writing by hand, so they get more height.
          body.write(r.every((c) => c.isEmpty) ? '<w:tr><w:trPr><w:trHeight w:val="440" w:hRule="atLeast"/></w:trPr>' : '<w:tr>');
          for (var ci = 0; ci < cols; ci++) {
            final text = ci < r.length ? r[ci] : '';
            body.write(
              '<w:tc><w:tcPr><w:tcW w:w="${widths[ci]}" w:type="dxa"/></w:tcPr>'
              '${para(DocPara(text, bold: ri < b.headerRows, size: 11))}</w:tc>',
            );
          }
          body.write('</w:tr>');
        }
        body.write('</w:tbl>');
    }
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
