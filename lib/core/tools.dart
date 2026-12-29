import 'package:material_ui/material_ui.dart';

import '../features/tools/affidavits_screen.dart';
import '../features/tools/age_screen.dart';
import '../features/tools/compress_screen.dart';
import '../features/tools/id_card_screen.dart';
import '../features/tools/images_to_pdf_screen.dart';
import '../features/tools/kruti_screen.dart';
import '../features/tools/photo_word_screen.dart';
import '../features/tools/passport_screen.dart';
import '../features/tools/pdf_convert_screens.dart';
import '../features/tools/pdf_pages_screen.dart';
import '../features/tools/photo_sign_screen.dart';
import '../features/tools/qr_screens.dart';
import '../features/tools/scan_screen.dart';
import '../features/tools/viewer_screen.dart';
import '../features/transfer/transfer_screen.dart';
import 'files.dart';
import 'i18n.dart';

/// The phone tabs, and the sections of the desktop home and sidebar.
enum ToolGroup {
  photo(Txt('फ़ोटो', 'Photos'), Txt('फ़ोटो, साइन और प्रिंट', 'Photos, signatures and printing'), '/'),
  pdf(Txt('PDF', 'PDF'), Txt('PDF का हर काम', 'Everything PDF'), '/pdf'),
  more(Txt('और टूल', 'More tools'), Txt('शपथ पत्र, QR और हिंदी टाइपिंग', 'Affidavits, QR and Hindi typing'), '/more');

  const ToolGroup(this.label, this.heading, this.path);
  final Txt label;
  final Txt heading;

  /// Where this group's tab lives on phones.
  final String path;
}

/// Every tool is one entry here. The phone tabs, search, the desktop
/// sidebar and "suggest a tool for this file" are all built from it.
class ToolDef {
  const ToolDef({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.group,
    required this.builder,
    this.accepts,
    this.keywords = '',
  });

  final String id;
  final Txt title;
  final Txt subtitle;
  final IconData icon;
  final ToolGroup group;
  final Widget Function() builder;

  /// What files the tool takes, for suggestions. Null = no files.
  final Pick? accepts;
  final String keywords;

  /// Transfer lives at its own path; every other tool under /tool/.
  String get route => toolRoutes[id] ?? '/tool/$id';

  bool matches(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return true;
    return '${title.hi} ${title.en} ${subtitle.hi} ${subtitle.en} $keywords'.toLowerCase().contains(s);
  }

  bool takes(String path) => accepts != null && acceptsPath(accepts!, path);
}

final tools = <ToolDef>[
  ToolDef(
    id: 'photo-sign',
    title: const Txt('फ़ोटो और साइन', 'Photo & signature'),
    subtitle: const Txt('सही KB और साइज़ में, नाम-तारीख के साथ', 'Exact KB and size, with name and date'),
    icon: Icons.portrait_outlined,
    group: ToolGroup.photo,
    accepts: Pick.images,
    keywords: 'photo sign signature thumb resize kb फोटो साइन अंगूठा हस्ताक्षर',
    builder: () => const PhotoSignScreen(),
  ),
  ToolDef(
    id: 'scan',
    title: const Txt('दस्तावेज़ स्कैन', 'Scan document'),
    subtitle: const Txt('किनारे काटें, सीधा करें, फ़ोटोकॉपी जैसा', 'Crop edges, straighten, photocopy look'),
    icon: Icons.document_scanner_outlined,
    group: ToolGroup.photo,
    accepts: Pick.images,
    keywords: 'scan scanner camera document स्कैन कैमरा',
    builder: () => const ScanScreen(),
  ),
  ToolDef(
    id: 'images-pdf',
    title: const Txt('फ़ोटो से PDF', 'Images to PDF'),
    subtitle: const Txt('कई फ़ोटो को एक PDF में', 'Many photos into one PDF'),
    icon: Icons.picture_as_pdf_outlined,
    group: ToolGroup.photo,
    accepts: Pick.images,
    keywords: 'jpg to pdf image convert पीडीएफ',
    builder: () => const ImagesToPdfScreen(),
  ),
  ToolDef(
    id: 'id-card',
    title: const Txt('ID कार्ड प्रिंट', 'ID card print'),
    subtitle: const Txt('आगे-पीछे एक A4 पर, असली साइज़ में', 'Front and back on one A4, true size'),
    icon: Icons.badge_outlined,
    group: ToolGroup.photo,
    accepts: Pick.images,
    keywords: 'aadhaar jan aadhaar pan voter card print आधार जन पैन',
    builder: () => const IdCardScreen(),
  ),
  ToolDef(
    id: 'passport',
    title: const Txt('पासपोर्ट फ़ोटो शीट', 'Passport photo sheet'),
    subtitle: const Txt('A4 या 4×6 पर कई फ़ोटो', 'Many photos on A4 or 4×6'),
    icon: Icons.grid_view_outlined,
    group: ToolGroup.photo,
    accepts: Pick.images,
    keywords: 'passport photo sheet print 35x45 पासपोर्ट',
    builder: () => const PassportScreen(),
  ),
  ToolDef(
    id: 'pdf-pages',
    title: const Txt('PDF जोड़ें और अलग करें', 'Merge & split PDF'),
    subtitle: const Txt('पेज जोड़ें, हटाएँ, घुमाएँ · खाली पेज · 1 MB के हिस्से', 'Join, remove, rotate · blank pages · split by size'),
    icon: Icons.layers_outlined,
    group: ToolGroup.pdf,
    accepts: Pick.pdfs,
    keywords: 'merge split join rotate delete reorder pages extract blank size mb n-up 2 per sheet 4 per sheet खाली शीट जोड़ें अलग पेज',
    builder: () => const PdfPagesScreen(),
  ),
  ToolDef(
    id: 'compress',
    title: const Txt('साइज़ कम करें', 'Reduce size'),
    subtitle: const Txt('PDF या फ़ोटो 200 KB से कम', 'PDF or photo under 200 KB'),
    icon: Icons.compress_outlined,
    group: ToolGroup.pdf,
    accepts: Pick.imagesOrPdfs,
    keywords: 'compress reduce kb mb size छोटा कम jpg png convert',
    builder: () => const CompressScreen(),
  ),
  ToolDef(
    id: 'pdf-images',
    title: const Txt('PDF से JPG', 'PDF to JPG'),
    subtitle: const Txt('हर पेज की फ़ोटो', 'Each page as an image'),
    icon: Icons.image_outlined,
    group: ToolGroup.pdf,
    accepts: Pick.pdfs,
    keywords: 'pdf to jpg image png फोटो',
    builder: () => const PdfToImagesScreen(),
  ),
  ToolDef(
    id: 'unlock',
    title: const Txt('PDF का पासवर्ड हटाएँ', 'Remove PDF password'),
    subtitle: const Txt('ई-आधार जैसी PDF, पासवर्ड पता हो तो', 'e.g. e-Aadhaar, when you know the password'),
    icon: Icons.lock_open_outlined,
    group: ToolGroup.pdf,
    accepts: Pick.pdfs,
    keywords: 'unlock password aadhaar decrypt पासवर्ड आधार',
    builder: () => const UnlockPdfScreen(),
  ),
  ToolDef(
    id: 'pdf-word',
    title: const Txt('PDF से Word', 'PDF to Word'),
    subtitle: const Txt('सिर्फ़ टेक्स्ट, बदलने के लिए', 'Text only, for editing'),
    icon: Icons.description_outlined,
    group: ToolGroup.pdf,
    accepts: Pick.pdfs,
    keywords: 'pdf to word docx doc text वर्ड',
    builder: () => const PdfToWordScreen(),
  ),
  ToolDef(
    id: 'view',
    title: const Txt('फ़ाइल देखें', 'View a file'),
    subtitle: const Txt('PDF और Word खोलकर पढ़ें', 'Open and read PDF and Word'),
    icon: Icons.visibility_outlined,
    group: ToolGroup.pdf,
    accepts: Pick.documents,
    keywords: 'viewer reader open read pdf word docx doc file print वर्ड पीडीएफ खोलें पढ़ें',
    builder: () => const ViewerScreen(),
  ),
  ToolDef(
    id: 'photo-word',
    title: const Txt('फ़ोटो से Word', 'Photo to Word'),
    subtitle: const Txt('छपे पेज की फ़ोटो से टाइप किया Word', 'Typed Word from a photo of a page'),
    icon: Icons.text_snippet_outlined,
    group: ToolGroup.more,
    accepts: Pick.images,
    keywords: 'ocr text word docx typing affidavit shapath patra photo to text image to word टाइप शपथ पत्र टेक्स्ट वर्ड',
    builder: () => const PhotoWordScreen(),
  ),
  ToolDef(
    id: 'affidavits',
    title: const Txt('शपथ पत्र फ़ॉर्मेट', 'Affidavit formats'),
    subtitle: const Txt('राशन, जाति, निवास… खाली या भरकर Word में', 'Ration, caste, residence, income… blank or filled, in Word'),
    icon: Icons.gavel_outlined,
    group: ToolGroup.more,
    keywords: 'affidavit shapath sapat patra format blank word docx ration caste jati mool niwas income aay birth janm marriage gap lost name खाली घोषणा जन्म विवाह वारिस',
    builder: () => const AffidavitsScreen(),
  ),
  ToolDef(
    id: 'qr',
    title: const Txt('QR कोड बनाएँ', 'Make a QR code'),
    subtitle: const Txt('लिंक, Wi-Fi, टेक्स्ट, फ़ोन नंबर', 'Link, Wi-Fi, text, phone number'),
    icon: Icons.qr_code_2_outlined,
    group: ToolGroup.more,
    keywords: 'qr url link wifi phone text क्यूआर',
    builder: () => const QrMakerScreen(),
  ),
  ToolDef(
    id: 'qr-read',
    title: const Txt('QR पढ़ें', 'Read a QR code'),
    subtitle: const Txt('फ़ोटो या कैमरे से', 'From a photo or the camera'),
    icon: Icons.qr_code_scanner_outlined,
    group: ToolGroup.more,
    accepts: Pick.images,
    keywords: 'qr scan read decode',
    builder: () => const QrReaderScreen(),
  ),
  ToolDef(
    id: 'kruti',
    title: const Txt('कृतिदेव और यूनिकोड', 'Kruti Dev and Unicode'),
    subtitle: const Txt('हिंदी टेक्स्ट दोनों तरफ़ बदलें', 'Convert Hindi text both ways'),
    icon: Icons.translate_outlined,
    group: ToolGroup.more,
    keywords: 'kruti dev krutidev unicode hindi font mangal कृतिदेव',
    builder: () => const KrutiScreen(),
  ),
  ToolDef(
    id: 'age',
    title: const Txt('आयु गणना', 'Age calculator'),
    subtitle: const Txt('किसी तारीख पर उम्र, भर्ती के लिए', 'Age on a cut-off date'),
    icon: Icons.event_outlined,
    group: ToolGroup.more,
    keywords: 'age calculator dob date उम्र आयु',
    builder: () => const AgeScreen(),
  ),
  ToolDef(
    id: 'transfer',
    title: const Txt('फ़ोन और कंप्यूटर', 'Phone and computer'),
    subtitle: const Txt('Wi-Fi या हॉटस्पॉट पर फ़ाइलें भेजें-लें', 'Send and receive over Wi-Fi or hotspot'),
    icon: Icons.wifi_outlined,
    group: ToolGroup.more,
    accepts: Pick.any,
    keywords: 'transfer wifi hotspot phone pc laptop receive send share फ़ोन कंप्यूटर',
    builder: () => const TransferScreen(),
  ),
];

/// Tools with a page of their own outside /tool/, and its path.
const toolRoutes = {'transfer': '/transfer'};

ToolDef? toolById(String id) {
  for (final t in tools) {
    if (t.id == id) return t;
  }
  return null;
}
