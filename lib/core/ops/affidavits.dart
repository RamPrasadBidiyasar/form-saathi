import '../i18n.dart';
import 'doc_formats.dart';
import 'small_ops.dart';

// Affidavits that Rajasthan e-Mitra counters are asked for.
//
// Those with FormatSource.printed follow a printed form in use (caste,
// residence, ration card, income, late birth...). The text is sworn to, so
// change nothing in it but spelling and the words for a man or woman.
// Those with FormatSource.draft have no fixed form: they are plain
// drafts, and the app says so.
//
// Marks in the text: {key} is a blank, [a|b] is the word for a man or a
// woman, <a|b> the same for the child. See DocFormat.build.

const _name = FormatField('name', Txt('आवेदक का नाम', "Applicant's name"), dots: 40);
const _relative = FormatField('relative', Txt('पिता / पति का नाम', "Father's / husband's name"), dots: 40);
const _father = FormatField('relative', Txt('पिता का नाम', "Father's name"), dots: 40);
const _age = FormatField('age', Txt('उम्र (वर्ष)', 'Age (years)'), dots: 8);
const _caste = FormatField('caste', Txt('जाति', 'Caste'), dots: 18);
const _address = FormatField('address', Txt('निवासी (पूरा पता)', 'Full address'), dots: 60);
const _village = FormatField('village', Txt('गाँव / शहर', 'Village / town'), dots: 24);
const _tehsil = FormatField('tehsil', Txt('तहसील', 'Tehsil'), dots: 24);
const _district = FormatField('district', Txt('जिला', 'District'), dots: 24);
const _relation = FormatField.relation();
const _sonDaughter = FormatField('relation', Txt('संबंध', 'Relation'), choices: ['पुत्र', 'पुत्री'], whenEmpty: '[पुत्र|पुत्री]');
const _childRelation = FormatField('child_relation', Txt('बच्चा', 'Child is'), choices: ['पुत्र', 'पुत्री'], whenEmpty: 'पुत्र/पुत्री');
const _child = FormatField('child', Txt('बच्चे का नाम', "Child's name"), dots: 36);

const _title = DocPara('शपथ पत्र', bold: true, center: true, size: 16, spaceAfter: 10);
const _verifyTitle = DocPara('सत्यापन', bold: true, center: true, size: 13, spaceAfter: 6);

DocPara _p(String text, {double after = 6}) => DocPara(text, spaceAfter: after);
DocPara _sub(String text) => DocPara(text, center: true, size: 11, spaceAfter: 8);
const _sign = DocEnds('दिनांक ....................', 'हस्ताक्षर शपथग्रहीता');
const _gap = DocPara('', spaceAfter: 10);

// ---------------------------------------------------------- ration card

const _memberTable = DocTable(
  [
    ['क्र.सं.', 'नाम', 'पिता', 'माता', 'जन्म दिनांक', 'मुखिया से संबंध'],
    ['', '', '', '', '', ''],
    ['', '', '', '', '', ''],
    ['', '', '', '', '', ''],
    ['', '', '', '', '', ''],
    ['', '', '', '', '', ''],
    ['', '', '', '', '', ''],
  ],
  widths: [0.08, 0.25, 0.18, 0.17, 0.15, 0.17],
);

const _rationFields = [_name, _relation, _relative, _caste, _address, _tehsil, _district];
const _rationNote = Txt('सदस्यों की टेबल Word में या प्रिंट पर हाथ से भरें।', 'Fill the table of members in Word, or by hand on the print.');

DocPara _rationOpening(String wish) => _p(
  'मैं, {name} {relation} श्री {relative} जाति {caste} निवासी {address} तहसील {tehsil} जिला {district} '
  'शपथपूर्वक उद्घोषणा [करता|करती] हूँ व बयान [करता|करती] हूँ कि $wish',
  after: 8,
);

DocPara _rationTruth({required bool cancels}) => _p(
  'उक्त तथ्य मेरी जानकारी के अनुसार सही व सत्य हैं, इनमें किसी प्रकार का कोई तथ्य छिपाया नहीं गया है। इस शपथ पत्र में अंकित '
  'तथ्य एवं जानकारी के गलत/मिथ्या होने पर मेरे विरुद्ध खाद्य सुरक्षा आपूर्ति अधिनियम के तहत कार्यवाही की जा सकती है'
  '${cancels ? ' एवं मेरा राशन कार्ड निरस्त किया जा सकता है' : ''}। ईश्वर मेरा साक्षी है।',
  after: 14,
);

final _rationWitnesses = <DocBlock>[
  _gap,
  const DocPara('प्रमाणीकरण', bold: true, center: true, size: 13, spaceAfter: 6),
  _p(
    'प्रमाणित किया जाता है कि उपरोक्त शपथग्रहीता को मैं व्यक्तिगत रूप से जानता हूँ तथा इन्होंने शपथ पत्र में जो अंकन किया है वह मेरी जानकारी के अनुसार सही व सत्य है।',
    after: 14,
  ),
  for (final s in [
    'हस्ताक्षर उत्तरदायी व्यक्ति',
    'दिनांक ..............................',
    'स्थान ...............................',
    'नाम .................................',
    'पता .................................',
    'पदनाम ..............................',
  ])
    DocEnds(s, s, half: true),
  _gap,
  const DocPara(
    '(दो उत्तरदायी व्यक्ति निम्न में से होंगे यथा संसद सदस्य/विधानसभा सदस्य/राजपत्रित अधिकारी/जिला प्रमुख/प्रधान/जिला परिषद सदस्य/सरपंच/'
    'ग्राम सेवक/पटवारी/नगर परिषद अध्यक्ष/पार्षद/विद्यालय के प्रधानाचार्य/राजकीय चिकित्सक/बी.डी.ओ./सहायक/कनिष्ठ अभियंता, बीट प्रभारी पुलिस आदि)',
    size: 10,
  ),
];

final _rationAdd = DocFormat(
  id: 'ration-add',
  group: FormatGroup.ration,
  title: const Txt('राशन कार्ड में नाम जुड़वाना', 'Ration card: add names'),
  note: _rationNote,
  fields: _rationFields,
  body: [
    _title,
    _rationOpening('मैं अपने राशन कार्ड में निम्न नाम जुड़वाना [चाहता|चाहती] हूँ।'),
    _memberTable,
    _gap,
    _rationTruth(cancels: true),
    _sign,
    _gap,
    _p(
      'मैं, {name} उपरोक्त सशपथ प्रमाणित [करता|करती] हूँ कि उक्त सदस्यों के नाम मैं अपने राशन कार्ड में अंकित करवाना [चाहता|चाहती] हूँ जो पूर्व में '
      'कहीं नहीं जुड़े हुए हैं एवं मैं भविष्य में भारत में कहीं भी उपरोक्त सदस्यों के नाम नहीं [जुड़वाऊँगा|जुड़वाऊँगी]।',
      after: 14,
    ),
    _sign,
    ..._rationWitnesses,
  ],
);

final _rationRemove = DocFormat(
  id: 'ration-remove',
  group: FormatGroup.ration,
  title: const Txt('राशन कार्ड से नाम हटवाना', 'Ration card: remove names'),
  note: _rationNote,
  fields: const [..._rationFields, FormatField('card', Txt('राशन कार्ड संख्या', 'Ration card number'), dots: 28)],
  body: [
    _title,
    _rationOpening('मैं अपने राशन कार्ड में से निम्न नाम हटवाना [चाहता|चाहती] हूँ।'),
    _memberTable,
    _gap,
    _p(
      'मैं, {name} उपरोक्त सशपथ प्रमाणित [करता|करती] हूँ कि राशन कार्ड संख्या {card} में से अपना नाम हटवाकर नया राशन कार्ड बनवाना [चाहता|चाहती] हूँ। '
      'मेरा नाम पूर्व में और कहीं भी नहीं जुड़ा हुआ है और मैं भविष्य में कहीं भी अपने नये राशन कार्ड के लिए आवेदन नहीं [करूँगा|करूँगी]।',
      after: 14,
    ),
    _sign,
    _gap,
    _rationTruth(cancels: true),
    _sign,
    ..._rationWitnesses,
  ],
);

final _rationCancel = DocFormat(
  id: 'ration-cancel',
  group: FormatGroup.ration,
  title: const Txt('राशन कार्ड निरस्त करवाना', 'Ration card: cancel'),
  note: const Txt(
    'छपे फ़ॉर्म की पहली लाइन में गलती से "नाम जुड़वाना" लिखा है, यहाँ "निरस्त करवाना" है। सदस्यों की टेबल Word में या प्रिंट पर भरें।',
    'The printed form says "add names" in its first line by mistake; here it says "cancel". Fill the table of members in Word or on the print.',
  ),
  fields: const [
    ..._rationFields,
    FormatField('card', Txt('राशन कार्ड संख्या', 'Ration card number'), dots: 28),
    FormatField('reason', Txt('निरस्त करवाने का कारण', 'Reason for cancelling'), dots: 440),
  ],
  body: [
    _title,
    _rationOpening('मैं अपना राशन कार्ड संख्या {card} निरस्त करवाना [चाहता|चाहती] हूँ।'),
    const DocPara('परिवार का सम्पूर्ण विवरण', center: true, spaceAfter: 6),
    _memberTable,
    _gap,
    _p('मैं, {name} उपरोक्त सशपथ प्रमाणित [करता|करती] हूँ कि मैं राशन कार्ड निम्न कारणों से निरस्त करवाना [चाहता|चाहती] हूँ :-'),
    _p('{reason}', after: 14),
    _sign,
    _gap,
    _rationTruth(cancels: false),
    _sign,
    ..._rationWitnesses,
  ],
);

final _foodSecurity = DocFormat(
  id: 'food-security',
  group: FormatGroup.ration,
  title: const Txt('खाद्य सुरक्षा (NFSA) स्वघोषणा', 'Food security (NFSA) declaration'),
  keywords: 'gehu ration nfsa khadya suraksha गेहूँ',
  fields: const [_name, _relation, _relative, _address],
  body: [
    const DocPara('शपथ पत्र / स्वघोषणा', bold: true, center: true, size: 16, spaceAfter: 10),
    _p(
      'मैं {name} {relation} श्री {relative} निवासी {address} यह घोषणा [करता|करती] हूँ कि खाद्य एवं नागरिक आपूर्ति विभाग द्वारा खाद्य सुरक्षा प्रदान '
      'करने के संबंध में जारी अधिसूचना दिनांक 20.07.2017 के बिन्दु संख्या 5 में अंकित निष्कासन की श्रेणियों में मैं/मेरा परिवार जाँच में '
      'निष्कासन की श्रेणियों में शामिल होना पाया जाता है तो मेरे/हमारे विरुद्ध कानूनी कार्यवाही की जा सकेगी।',
      after: 36,
    ),
    const DocEnds('दिनांक ....................', '(हस्ताक्षर अपीलार्थी)'),
    const DocPara('स्थान ....................'),
  ],
);

// ------------------------------------------------- residence and caste

final _residenceTruth = <DocBlock>[
  _gap,
  _verifyTitle,
  _p('मैं उपरोक्त शपथग्रहीता सत्यापित [करता|करती] हूँ कि उक्त शपथ पत्र में वर्णित समस्त तथ्य सत्य एवं सही हैं। ईश्वर मेरा साक्षी है।', after: 30),
  _sign,
];

const _nativeOf = FormatField('native', Txt('कहाँ के मूल निवासी', 'Native of'), dots: 40);

final _residenceAdult = DocFormat(
  id: 'residence-adult',
  group: FormatGroup.residence,
  title: const Txt('मूल निवास (बालिग)', 'Residence certificate (adult)'),
  keywords: 'mool niwas domicile bonafide',
  fields: const [_name, _sonDaughter, _father, _address, _nativeOf, FormatField('school', Txt('शिक्षा कहाँ से', 'Educated at'), dots: 40)],
  body: [
    _title,
    _sub('(मूल निवास प्रमाण-पत्र हेतु, बालिग होने की दशा में)'),
    _p('मैं, {name} {relation} श्री {relative} निवासी {address} राजस्थान [का|की] हूँ व सशपथ बयान [करता|करती] हूँ कि :-'),
    _p('1. यह है कि मैं {native} [का|की] मूल निवासी हूँ।'),
    _p('2. यह है कि मैं वर्तमान में उक्त पते पर निवास कर [रहा|रही] हूँ।'),
    _p('3. यह है कि मेरी समस्त शिक्षा {school} की है।'),
    _p('4. यह है कि मैंने अभी अपना मूल निवास प्रमाण-पत्र भारत वर्ष के किसी भी स्थान से नहीं बनवाया है।'),
    _p('5. यह है कि मैं यह सशपथ पत्र अपना मूल निवास प्रमाण-पत्र बनवाने के लिए प्रस्तुत कर [रहा|रही] हूँ।', after: 30),
    _sign,
    ..._residenceTruth,
  ],
);

final _residenceMinor = DocFormat(
  id: 'residence-minor',
  group: FormatGroup.residence,
  title: const Txt('मूल निवास (नाबालिग बच्चे का)', 'Residence certificate (minor child)'),
  keywords: 'mool niwas domicile bonafide child',
  fields: const [
    _name,
    _relation,
    _relative,
    _address,
    _nativeOf,
    _child,
    _childRelation,
    FormatField('child_age', Txt('बच्चे की आयु (वर्ष)', "Child's age (years)"), dots: 10),
    FormatField('birthplace', Txt('बच्चे का जन्म स्थान', "Child's birthplace"), dots: 36),
    FormatField('school', Txt('बच्चा कहाँ पढ़ता है', 'Child studies at'), dots: 36),
  ],
  body: [
    _title,
    _sub('(मूल निवास प्रमाण-पत्र हेतु, नाबालिग होने की दशा में)'),
    _p('मैं, {name} {relation} श्री {relative} निवासी {address} राजस्थान [का|की] हूँ व सशपथ बयान [करता|करती] हूँ कि :-'),
    _p('1. यह है कि मैं {native} [का|की] मूल निवासी हूँ।'),
    _p(
      '2. यह है कि {child} <मेरा|मेरी> {child_relation} है, जो नाबालिग है, इस कारण से यह शपथ पत्र मैं अपनी ओर से पेश कर [रहा|रही] हूँ, जिसकी आयु करीबन {child_age} वर्ष है।',
    ),
    _p('3. यह है कि <मेरे|मेरी> उक्त {child_relation} का जन्म {birthplace} में ही हुआ है।'),
    _p('4. यह है कि <मेरा|मेरी> {child_relation} शिक्षा का अध्ययन भी {school} कर <रहा|रही> है।'),
    _p('5. यह है कि मैंने उपरोक्त का मूल निवास प्रमाण-पत्र भारत वर्ष के किसी भी स्थान से नहीं बनवाया है।'),
    _p('6. यह है कि मैं यह शपथ पत्र <अपने|अपनी> {child_relation} का मूल निवास प्रमाण-पत्र बनवाने के लिए प्रस्तुत कर [रहा|रही] हूँ।', after: 30),
    _sign,
    ..._residenceTruth,
  ],
);

final _residenceWife = DocFormat(
  id: 'residence-wife',
  group: FormatGroup.residence,
  title: const Txt('मूल निवास (विवाहित महिला)', 'Residence certificate (married woman)'),
  keywords: 'mool niwas domicile bonafide',
  fields: const [_name, FormatField('relative', Txt('पति का नाम', "Husband's name"), dots: 40), _address],
  body: [
    _title,
    _sub('(मूल निवास प्रमाण-पत्र हेतु, विवाहित महिलाओं के लिए)'),
    _p('मैं, {name} पत्नी श्री {relative} निवासी {address} राजस्थान की हूँ व सशपथ बयान करती हूँ कि :-'),
    _p('1. यह है कि मैं विवाह पश्चात उपरोक्त पते पर निवास करती हूँ।'),
    _p('2. यह है कि मेरे पति श्री {relative} राजस्थान के मूल निवासी हैं।'),
    _p('3. यह है कि मैंने अभी अपना मूल निवास प्रमाण-पत्र भारत वर्ष के किसी भी स्थान से नहीं बनवाया है।'),
    _p('4. यह है कि मैं यह सशपथ पत्र अपना मूल निवास प्रमाण-पत्र बनवाने के लिए प्रस्तुत कर रही हूँ।', after: 30),
    _sign,
    _gap,
    _verifyTitle,
    _p('मैं उपरोक्त शपथग्रहीता सत्यापित करती हूँ कि उक्त शपथ पत्र में वर्णित समस्त तथ्य सत्य एवं सही हैं। ईश्वर मेरा साक्षी है।', after: 30),
    _sign,
  ],
);

const _casteFields = [_name, _sonDaughter, _father, _address, _village, _tehsil, _district, _caste];

DocPara _casteOpening() => _p(
  'मैं {name} {relation} श्री {relative} निवासी {address} गाँव/शहर {village} तहसील {tehsil} जिला {district} राजस्थान [का|की] हूँ। '
  'मैं शपथ पूर्वक बयान [करता|करती] हूँ कि :-',
);

DocFormat _casteList({required String id, required Txt title, required String list, required String keywords}) => DocFormat(
  id: id,
  group: FormatGroup.residence,
  title: title,
  keywords: 'jati praman patra caste $keywords',
  fields: _casteFields,
  body: [
    _title,
    _sub('(जाति प्रमाण-पत्र हेतु)'),
    _casteOpening(),
    _p('1. मैं राजस्थान के $list की अधिकृत सूची में सम्मिलित जाति {caste} [का|की] सदस्य हूँ।'),
    _p('2. मैं उपरोक्त प्रकरणों की साक्ष्य हेतु आवश्यक प्रमाण/साक्ष्य उपलब्ध कराने को तैयार हूँ।'),
    _p('3. मैं और मेरा परिवार अन्य राज्य से राजस्थान राज्य में माइग्रेट (विस्थापित) होकर नहीं आये हैं।'),
    _p('4. यह कि मैंने किसी भी जिले/प्रदेश से जाति का प्रमाण पत्र नहीं बनवाया है।', after: 36),
    _sign,
  ],
);

final _casteObc = _casteList(
  id: 'caste-obc',
  title: const Txt('जाति प्रमाण पत्र (OBC)', 'Caste certificate (OBC)'),
  list: 'अन्य पिछड़ा वर्ग',
  keywords: 'obc pichhda पिछड़ा',
);

final _casteScSt = _casteList(
  id: 'caste-sc-st',
  title: const Txt('जाति प्रमाण पत्र (SC / ST)', 'Caste certificate (SC / ST)'),
  list: 'अनुसूचित जाति/जनजाति वर्ग',
  keywords: 'sc st anusuchit अनुसूचित',
);

final _casteGeneral = DocFormat(
  id: 'caste-general',
  group: FormatGroup.residence,
  title: const Txt('जाति प्रमाण पत्र (सामान्य वर्ग)', 'Caste certificate (General)'),
  keywords: 'jati praman patra caste general samanya',
  fields: const [..._casteFields, FormatField('purpose', Txt('किस काम के लिए', 'Needed for'), dots: 40)],
  body: [
    _title,
    _sub('(सामान्य वर्ग के जाति प्रमाण-पत्र हेतु)'),
    _casteOpening(),
    _p('1. यह कि मैं उक्त पते पर निवास [करता|करती] हूँ।'),
    _p('2. यह कि मैं राजस्थान के सामान्य वर्ग की जाति {caste} [का|की] सदस्य हूँ।'),
    _p('3. मैं उपरोक्त प्रकरणों की साक्ष्य हेतु आवश्यक प्रमाण/साक्ष्य उपलब्ध कराने को तैयार हूँ।'),
    _p('4. मैं और मेरा परिवार अन्य राज्य से राजस्थान राज्य में माइग्रेट (विस्थापित) होकर नहीं आये हैं।'),
    _p('5. यह कि मैंने किसी भी जिले/प्रदेश से जाति का प्रमाण पत्र नहीं बनवाया है।'),
    _p('6. मुझे सामान्य वर्ग की जाति के प्रमाण पत्र की {purpose} कार्य हेतु आवश्यकता है।', after: 30),
    _sign,
    _gap,
    _verifyTitle,
    _p('मैं सत्यापित [करता|करती] हूँ कि उपर्युक्त विशिष्टियाँ मेरे सर्वोत्तम ज्ञान और विश्वास के अनुसार सत्य हैं, ईश्वर मेरा साक्षी है।', after: 30),
    _sign,
    _gap,
    const DocPara('(अभिशंषा करने वाले उत्तरदायी व्यक्ति के हस्ताक्षर मय मोहर)', size: 10),
  ],
);

final _minority = DocFormat(
  id: 'minority',
  group: FormatGroup.residence,
  title: const Txt('अल्पसंख्यक प्रमाण पत्र', 'Minority certificate'),
  keywords: 'alpsankhyak muslim sikh jain christian',
  note: const Txt(
    'बिंदु 7 सिर्फ़ तब रखें जब प्रमाण पत्र नाबालिग बच्चे का हो, नहीं तो Word में हटा दें।',
    "Keep point 7 only when the certificate is for a minor child; otherwise delete it in Word.",
  ),
  fields: const [
    _name,
    _sonDaughter,
    _father,
    _address,
    _village,
    _tehsil,
    _district,
    FormatField('community', Txt('वर्ग / समुदाय', 'Community'), dots: 24),
    FormatField('dob', Txt('जन्म दिनांक', 'Date of birth'), dots: 20),
    FormatField('birthplace', Txt('जन्म स्थान', 'Birthplace'), dots: 28),
    _child,
    _childRelation,
  ],
  body: [
    _title,
    _sub('(अल्पसंख्यक समुदाय के प्रमाण-पत्र हेतु)'),
    _casteOpening(),
    _p('1. मैं राजस्थान के अल्पसंख्यक समुदाय के वर्ग/समुदाय {community} [का|की] सदस्य हूँ।'),
    _p(
      '2. यह कि मैं एवं मेरा परिवार जन्म से ही वर्ग/समुदाय {community} के हैं। मेरा जन्म दिनांक {dob} को स्थान {birthplace} में हुआ था तथा जन्म के उपरान्त मैंने आज तक किसी भी प्रकार से धर्म परिवर्तन नहीं किया है।',
    ),
    _p(
      '3. यह कि मैं भारत सरकार की अधिसूचना क्रमांक एफ.1/11/93 एम.सी.(डी) दिनांक 23-10-1993 के द्वारा अधिसूचित राजस्थान राज्य के लिये अल्पसंख्यक वर्ग/समुदाय की अधिकृत व '
      'अधिसूचित सूची में सम्मिलित वर्गों में से {community} वर्ग/समुदाय [का|की] सदस्य हूँ व मूल रूप से जिले {district} राजस्थान [का|की] स्थाई निवासी हूँ।',
    ),
    _p('4. मैं उपरोक्त प्रकरणों की साक्ष्य हेतु आवश्यक प्रमाण/साक्ष्य उपलब्ध कराने को तैयार हूँ।'),
    _p('5. मैं राजस्थान राज्य [का|की] मूल निवासी हूँ तथा मैं अपने परिवार के साथ उक्त पते पर निवास कर [रहा|रही] हूँ।'),
    _p('6. यह कि मैंने किसी भी जिला/प्रदेश/तहसील/उपखण्ड से अल्पसंख्यक समुदाय का प्रमाण पत्र नहीं बनवाया है।'),
    _p(
      '7. यह कि यह शपथ पत्र मैं <अपने|अपनी> नाबालिग {child_relation} {child} के नाम का अल्पसंख्यक समुदाय {community} का प्रमाण पत्र प्राप्त करने के लिए प्रस्तुत कर [रहा|रही] हूँ।',
      after: 26,
    ),
    _sign,
    _gap,
    _verifyTitle,
    _p(
      'मैं {name} उपरोक्त शपथग्रहीता सत्यापित [करता|करती] हूँ कि शपथ पत्र में अंकित समस्त इबारत मेरी जानकारी में सही व सत्य है, इसमें कुछ भी नहीं छिपाया है। ईश्वर मेरा साक्षी है।',
      after: 26,
    ),
    _sign,
    _gap,
    const DocPara('(अभिशंषा करने वाले उत्तरदायी व्यक्ति के हस्ताक्षर)', size: 10),
  ],
);

// ---------------------------------------------------------------- income

final _income = DocFormat(
  id: 'income',
  group: FormatGroup.income,
  title: const Txt('आय का घोषणा पत्र', 'Income declaration'),
  keywords: 'aay income scholarship छात्रवृत्ति',
  fields: const [
    _name,
    _relation,
    _relative,
    _age,
    _caste,
    _address,
    _district,
    FormatField('job', Txt('पेशा / काम', 'Occupation'), dots: 30),
    FormatField('taxpayer', Txt('आयकर दाता', 'Pays income tax'), choices: ['हूँ', 'नहीं हूँ'], whenEmpty: 'हूँ/नहीं हूँ'),
    FormatField('income', Txt('सालाना आय (अंकों में)', 'Yearly income (figures)'), dots: 20),
    FormatField('income_words', Txt('सालाना आय (शब्दों में)', 'Yearly income (words)'), dots: 50),
  ],
  body: [
    const DocPara('(यहाँ पासपोर्ट साइज़ फ़ोटो लगाएँ)', right: true, size: 10),
    const DocPara('आय का घोषणा पत्र', bold: true, center: true, size: 16, spaceAfter: 2),
    _title,
    _p(
      'मैं {name} {relation} श्री {relative} उम्र {age} वर्ष जाति {caste} निवासी {address} जिला {district} राज्य राजस्थान [का|की] हूँ। मैं शपथपूर्वक बयान [करता|करती] हूँ कि :-',
    ),
    _p('1. यह है कि मैं उक्त पते पर निवास [करता|करती] हूँ।'),
    _p('2. यह है कि मैं स्वयं पेशे से {job} पर कार्यरत हूँ और आयकर दाता {taxpayer}।'),
    _p(
      '3. यह है कि मेरे परिवार की समस्त स्रोतों से वार्षिक आय अंकों में {income} रुपये (शब्दों में {income_words}) है। इसके अलावा मेरे पास आय का कोई अन्य स्रोत नहीं है।',
      after: 22,
    ),
    const DocPara('शपथकर्ता', right: true, bold: true),
    _verifyTitle,
    _p(
      'मैं उपरोक्त शपथकर्ता शपथपूर्वक तस्दीक [करता|करती] हूँ कि मेरे द्वारा लिखवाये गये उपरोक्त तमाम तथ्य मेरे निजी ज्ञान व जानकारी से सही व सत्य हैं। ईश्वर सत्य बोलने में मेरी मदद करें।',
      after: 22,
    ),
    const DocPara('शपथकर्ता', right: true, bold: true),
    const DocPara('दो उत्तरदायी व्यक्तियों का विवरण', bold: true, center: true, size: 13, spaceAfter: 6),
    for (final w in ['प्रथम', 'द्वितीय']) ...[
      _p(
        'मैं ........................................ पुत्र/पुत्री श्री ........................................ निवासी ............................................................ पद .............................. विभाग का नाम ..............................',
        after: 18,
      ),
      DocPara('हस्ताक्षर $w गवाह', right: true),
    ],
    const DocPara('प्रमाणित (ओथ कमिश्नर/नोटेरी पब्लिक)', spaceAfter: 6),
    const DocPara(
      'नोट :- अभिशंषा करने वाले उत्तरदायी व्यक्ति - सरपंच/ग्रामसेवक, पटवारी, राजपत्रित अधिकारी, प्रधानाध्यापक/डॉक्टर/प्रधान/सहायक अभियन्ता',
      size: 10,
    ),
  ],
);

const _rupees = 14;
final _pensionIncome = DocFormat(
  id: 'pension-income',
  group: FormatGroup.income,
  title: const Txt('पेंशन के लिए आय का घोषणा पत्र', 'Income declaration for pension'),
  keywords: 'pension vridha vidhwa viklang वृद्धावस्था विधवा सामाजिक सुरक्षा',
  fields: const [
    _name,
    _relative,
    _age,
    _address,
    _tehsil,
    _district,
    FormatField('pin', Txt('पिन कोड', 'PIN code'), dots: 12),
    FormatField('land', Txt('कृषि भूमि से आय (रु.)', 'Income from farm land'), dots: _rupees),
    FormatField('service', Txt('वृत्ति, अनुदान आदि से आय (रु.)', 'Income from profession, grants'), dots: _rupees),
    FormatField('salary', Txt('वेतन, पेंशन, मजदूरी से आय (रु.)', 'Income from salary, pension, wages'), dots: _rupees),
    FormatField('business', Txt('दुकान, किराया, ब्याज से आय (रु.)', 'Income from shop, rent, interest'), dots: _rupees),
    FormatField('other', Txt('अन्य स्रोतों से आय (रु.)', 'Other income'), dots: _rupees),
    FormatField('income', Txt('कुल वार्षिक आय (रु.)', 'Total yearly income'), dots: _rupees),
  ],
  body: [
    const DocPara('प्रारूप एस.एस.पी. I का भाग- IV', center: true, bold: true),
    const DocPara('आय का घोषणा पत्र', bold: true, center: true, size: 16),
    _sub('(सामाजिक सुरक्षा पेंशन योजनाओं के लिए)'),
    _p('पेंशन का प्रकार :-  ☐ वृद्धावस्था   ☐ विधवा/परित्यक्ता/तलाकशुदा   ☐ विशेष योग्यजन   ☐ अन्य'),
    _p('1. प्रार्थी का नाम {name} पिता/पति का नाम श्री {relative} आयु {age} वर्ष'),
    _p('2. निवास स्थान का पूर्ण पता :- {address} तहसील {tehsil} जिला {district} पिन {pin}'),
    _p('3. स्वयं/स्वयं की एवं पति/पत्नी की समस्त स्रोतों से सम्मिलित वार्षिक आय का विवरण :-'),
    const DocTable([
      ['(i) कृषि भूमि आदि से आय: रु. {land}', '(ii) वृत्ति, सेवा लाभ, अनुदान, निकाय आदि से आय: रु. {service}'],
      [
        '(iii) वेतन, पेंशन, भत्ते, मानदेय, नियोजन, मजदूरी आदि से आय: रु. {salary}',
        '(iv) मशीनरी, किराये, दुकान, कारोबार, व्यवसाय या ब्याज, लाभांश से आय: रु. {business}',
      ],
      ['(v) अन्य स्रोतों से आय: रु. {other}', 'कुल वार्षिक आय: रु. {income}'],
    ], headerRows: 0),
    _gap,
    _p('मैं प्रमाणित [करता|करती] हूँ कि उपरोक्त विवरण मेरी जानकारी एवं विश्वास के अनुसार सही है।', after: 24),
    const DocEnds('दिनांक ....................', 'प्रार्थी का नाम व हस्ताक्षर'),
    _gap,
    const DocPara('उत्तरदायी व्यक्ति का साक्ष्य प्रमाण पत्र', bold: true, center: true, size: 13, spaceAfter: 6),
    _p(
      'मैं शपथपूर्वक बयान करता/करती हूँ कि प्रार्थी/प्रार्थिया {name} पुत्र/पुत्री/पत्नी श्री {relative} निवासी {address} को भली प्रकार से जानता/जानती हूँ। प्रार्थी/प्रार्थिया द्वारा उपरोक्तानुसार की गई घोषणा का मैं साक्षी हूँ। मेरी जानकारी में उक्त वर्णित आय के अलावा प्रार्थी/प्रार्थिया के पास आय का कोई अन्य स्रोत नहीं है।',
      after: 24,
    ),
    const DocPara('हस्ताक्षर/उत्तरदायी गवाह', right: true),
    const DocPara('नाम ..............................', right: true),
    const DocPara('(पद नाम मय दिनांक)', right: true, spaceAfter: 8),
    const DocPara(
      'नोट :- उत्तरदायी व्यक्ति यथा संसद सदस्य/विधानसभा सदस्य/जिला प्रमुख/प्रधान/जिला परिषद सदस्य/सरपंच/वार्ड पंच/महापौर/उपमहापौर/नगर निगम सदस्य/नगर पालिका अध्यक्ष/उपाध्यक्ष/वार्ड पार्षद/वार्ड मेम्बर/कार्यपालक मजिस्ट्रेट/राजकीय अधिकारी/कर्मचारी से अभिशंषा करवाएँ।',
      size: 10,
    ),
  ],
);

// ---------------------------------------------------- birth and marriage

final _birthLate = DocFormat(
  id: 'birth-late',
  group: FormatGroup.family,
  title: const Txt('जन्म पंजीयन, एक वर्ष बाद', 'Birth registration after one year'),
  keywords: 'janm birth certificate delayed vilamb विलंब जन्म प्रमाण पत्र',
  note: const Txt(
    'बिंदु 4 घर पर हुए जन्म के लिए है। अस्पताल में जन्म हुआ हो तो Word में बदलें।',
    'Point 4 is for a birth at home. Change it in Word for a hospital birth.',
  ),
  fields: const [
    _name,
    _relation,
    _relative,
    _age,
    _address,
    FormatField('kin', Txt('बच्चे से संबंध', 'Relation to the child'), dots: 20),
    FormatField('mother', Txt('माता का नाम', "Mother's name"), dots: 36),
    FormatField('child_relation', Txt('बच्चा', 'Child is'), choices: ['लड़का', 'लड़की'], whenEmpty: 'लड़का/लड़की'),
    _child,
    FormatField('sex', Txt('लिंग', 'Sex'), choices: ['पुरुष', 'स्त्री'], dots: 12),
    FormatField('dob', Txt('जन्म तिथि', 'Date of birth'), dots: 20),
    FormatField('birthplace', Txt('जन्म स्थान का पूर्ण पता', 'Full address of birthplace'), dots: 50),
    FormatField('ward', Txt('वार्ड नं.', 'Ward no.'), dots: 8),
    FormatField('father', Txt('बच्चे के पिता का नाम', "Child's father's name"), dots: 36),
    FormatField('then_address', Txt('जन्म के समय माता/पिता का पता', "Parents' address at birth"), dots: 50),
    FormatField('home_address', Txt('माता/पिता का स्थाई पता', "Parents' permanent address"), dots: 50),
    FormatField('town', Txt('शहर / गाँव', 'Town / village'), dots: 24),
    FormatField('today', Txt('आज का दिनांक', "Today's date"), dots: 18),
  ],
  body: [
    const DocPara(
      'जन्म और मृत्यु रजिस्ट्रीकरण अधिनियम, 1969 की धारा 13(3) व तत्अधीन बने राजस्थान जन्म और मृत्यु रजिस्ट्रीकरण नियम, 2000 के नियम 9(3) के तहत कार्यपालक मजिस्ट्रेट से आदेश जारी कराने हेतु प्रस्तुत किये जाने वाले शपथ पत्र का प्रारूप (पाई पेपर पर नोटेरी से सत्यापित करावें)',
      size: 10,
      bold: true,
      spaceAfter: 6,
    ),
    const DocPara('(यहाँ नोटेरी प्रमाणित पासपोर्ट साइज़ फ़ोटो लगाएँ)', right: true, size: 10),
    const DocPara('शपथ पत्र (जन्म)', bold: true, center: true, size: 16),
    _sub('(एक वर्ष बाद जन्म की सूचना देने पर)'),
    _p('मैं {name} {relation} श्री {relative} वर्तमान आयु {age} वर्ष निवासी {address} (लड़का/लड़की से सम्बन्ध) {kin} शपथ पूर्वक बयान [करता|करती] हूँ कि :-'),
    _p(
      '1. यह कि श्रीमती {mother} ने एक जीवित {child_relation} जिसका नाम {child} लिंग {sex} जन्म तिथि {dob} जन्म स्थान का पूर्ण पता {birthplace} जन्म स्थान का वार्ड नं. {ward} '
      'पिता का नाम {father} बच्चे के जन्म के समय माता/पिता का पता {then_address} माता/पिता का स्थाई पता {home_address} को {town} शहर/गाँव में जन्म दिया है।',
    ),
    _p('2. यह कि {child_relation} के आवश्यकतानुसार नाम व जन्म दिनांक के दस्तावेज और माता-पिता व मेरे नाम व पते के दस्तावेज संलग्न कर [रहा|रही] हूँ।'),
    _p('3. यह कि शपथ पत्र पर मेरी वर्तमान फोटो चस्पा कर दी गई है।'),
    _p('4. इस बच्चे का जन्म अस्पताल में नहीं हुआ था, मेरे घर पर ही हुआ था।'),
    _p(
      '5. यह कि उक्त जन्म का पंजीयन आज दिनांक {today} से पहले किसी के भी द्वारा एवं मैंने कहीं भी किसी भी रजिस्ट्रार/उपरजिस्ट्रार के पास दर्ज नहीं करवाया है और जन्म का प्रमाण पत्र प्राप्त नहीं किया है, ना ही भविष्य में कहीं दर्ज [करवाऊँगा|करवाऊँगी]।',
      after: 22,
    ),
    const DocPara('अंगूठा निशान/हस्ताक्षर शपथग्रहीता', right: true),
    _verifyTitle,
    _p(
      'मैं उपरोक्त {name} शपथग्रहीता सत्यापित [करता|करती] हूँ कि शपथ पत्र में अंकित सभी तथ्य सही व सत्य हैं। मेरे द्वारा दिये गये शपथ पत्र में किसी भी प्रकार की असत्यता नहीं है। अगर भविष्य में असत्यता पाई जाती है तो मैं स्वयं जिम्मेदार [रहूँगा|रहूँगी]। ईश्वर साक्षी है।',
      after: 22,
    ),
    const DocPara('अंगूठा निशान/हस्ताक्षर शपथग्रहीता', right: true),
    _gap,
    const DocPara('आदेश पत्र', bold: true, center: true, size: 13, spaceAfter: 6),
    _p(
      'उपरोक्तानुसार आवेदक द्वारा दिये गये शपथ पत्र के विवरण एवं दस्तावेजों के आधार पर यह प्रमाणित किया जाता है कि उक्त हल्फनामा मेरे समक्ष लिया गया है। जन्म-मृत्यु रजिस्ट्रीकरण अधिनियम, 1969 की धारा 13(3) एवं राजस्थान जन्म एवं मृत्यु रजिस्ट्रीकरण नियम, 2000 के नियम 9(3) के अन्तर्गत घटना की शुद्धता का सत्यापन कर स्थानीय रजिस्ट्रार जन्म-मृत्यु को यह आदेशित किया जाता है कि उक्त जन्म के विहित विलम्ब शुल्क रुपये 1/- लेकर रजिस्ट्रार/उप रजिस्ट्रार द्वारा दर्ज कर लिया जावें।',
    ),
    _p('मेरे हस्ताक्षर व मोहर से आज दिनांक .............................. को जारी किया गया।', after: 30),
    const DocPara('हस्ताक्षर कार्यपालक मजिस्ट्रेट मय मोहर', right: true),
  ],
);

final _birthWitness = DocFormat(
  id: 'birth-witness',
  group: FormatGroup.family,
  title: const Txt('जन्म पंजीयन के गवाह का शपथ पत्र', "Birth registration: witness's affidavit"),
  keywords: 'janm birth gawah witness गवाह',
  note: const Txt('दो गवाह हों तो हर गवाह का अलग बनाएँ।', 'For two witnesses, make one each.'),
  fields: const [
    FormatField('name', Txt('गवाह का नाम', "Witness's name"), dots: 40),
    _relation,
    _relative,
    _age,
    _caste,
    _address,
    _tehsil,
    _district,
    FormatField('village', Txt('गवाह का गाँव', "Witness's village"), dots: 28),
    FormatField('child', Txt('जिसका जन्म हुआ, उसका नाम', 'Name of the person born'), dots: 36),
    FormatField('child_relation', Txt('उसका संबंध', 'Their relation'), choices: ['पुत्र', 'पुत्री', 'पत्नी'], whenEmpty: 'पुत्र/पुत्री/पत्नी'),
    FormatField('child_relative', Txt('उसके पिता / पति का नाम', "Their father's / husband's name"), dots: 36),
    FormatField('child_caste', Txt('उसकी जाति', 'Their caste'), dots: 18),
    FormatField('child_address', Txt('उसका पता (तहसील, जिला सहित)', 'Their address, with tehsil and district'), dots: 60),
    FormatField('dob', Txt('जन्म दिनांक', 'Date of birth'), dots: 20),
    FormatField('birthplace', Txt('जन्म का गाँव / शहर', 'Village / town of birth'), dots: 28),
  ],
  body: [
    const DocPara('(यहाँ पासपोर्ट साइज़ फ़ोटो लगाएँ)', right: true, size: 10),
    const DocPara('गवाह द्वारा दिया जाने वाला शपथ पत्र', bold: true, center: true, size: 16, spaceAfter: 10),
    _p(
      'मैं {name} {relation} श्री {relative} उम्र {age} वर्ष जाति {caste} निवासी {address} तहसील {tehsil} जिला {district} (राज.) शपथ पूर्वक बयान [करता|करती] हूँ कि :-',
    ),
    _p('1. मैं शपथ पूर्वक बयान [करता|करती] हूँ कि मैं ग्राम {village} [का|की] मूल निवासी हूँ तथा अपने परिवार सहित ग्राम {village} में निवास [करता|करती] हूँ।'),
    _p(
      '2. यह है कि श्री/सुश्री/श्रीमती {child} {child_relation} श्री {child_relative} जाति {child_caste} निवासी {child_address} का दिनांक {dob} को ग्राम/शहर {birthplace} में जन्म हुआ है, जिनको मैं अच्छी तरह से [जानता|जानती] हूँ।',
      after: 22,
    ),
    const DocEnds('दिनांक ....................', 'हस्ताक्षर/अंगूठा शपथग्रहीता'),
    const DocEnds('स्थान ....................', 'मोबाइल नम्बर ....................'),
    _gap,
    _verifyTitle,
    _p(
      'मैं {name} हल्फ से सत्यापित [करता|करती] हूँ कि उक्त शपथ पत्र की इबारत मेरे निजी ज्ञान एवं विश्वास के अनुसार सही एवं सत्य है। ईश्वर मेरी मदद करें।',
      after: 22,
    ),
    const DocEnds('दिनांक ....................', 'हस्ताक्षर/अंगूठा शपथग्रहीता'),
    const DocEnds('स्थान ....................', 'मोबाइल नम्बर ....................'),
  ],
);

// ----------------------------------------- drafts, with no printed form

const _draftFields = [_name, _relation, _relative, _age, _caste, _address, _tehsil, _district];

/// The shape every general affidavit shares.
DocFormat _draft({
  required String id,
  required FormatGroup group,
  required Txt title,
  required String keywords,
  required String subject,
  required List<FormatField> fields,
  required List<String> points,
  Txt? note,
}) => DocFormat(
  id: id,
  group: group,
  source: FormatSource.draft,
  title: title,
  keywords: keywords,
  note: note,
  fields: [..._draftFields, ...fields],
  body: [
    _title,
    _sub('($subject)'),
    _p(
      'मैं {name} {relation} श्री {relative} उम्र {age} वर्ष जाति {caste} निवासी {address} तहसील {tehsil} जिला {district} (राज.) [का|की] हूँ व शपथपूर्वक बयान [करता|करती] हूँ कि :-',
    ),
    for (final (i, s) in points.indexed) _p('${i + 1}. $s', after: i == points.length - 1 ? 30 : 6),
    const DocEnds('दिनांक ....................', 'हस्ताक्षर शपथकर्ता'),
    _gap,
    _verifyTitle,
    _p(
      'मैं उपरोक्त शपथकर्ता सत्यापित [करता|करती] हूँ कि इस शपथ पत्र में लिखे सभी तथ्य मेरी निजी जानकारी के अनुसार सही व सत्य हैं, इनमें कुछ भी असत्य नहीं है और न ही कोई तथ्य छिपाया गया है। ईश्वर मेरी मदद करें।',
      after: 30,
    ),
    const DocEnds('स्थान ....................', 'हस्ताक्षर शपथकर्ता'),
  ],
);

final _nameDifference = _draft(
  id: 'name-difference',
  group: FormatGroup.other,
  title: const Txt('दस्तावेज़ों में नाम का अंतर', 'Different names in documents'),
  keywords: 'naam antar name mismatch correction same person एक ही व्यक्ति सुधार',
  subject: 'दस्तावेज़ों में नाम के अंतर हेतु',
  fields: const [
    FormatField('doc1', Txt('पहला दस्तावेज़', 'First document'), hint: 'आधार कार्ड', dots: 28),
    FormatField('name1', Txt('उसमें लिखा नाम', 'Name written in it'), dots: 36),
    FormatField('doc2', Txt('दूसरा दस्तावेज़', 'Second document'), hint: '10वीं की अंकतालिका', dots: 28),
    FormatField('name2', Txt('उसमें लिखा नाम ', 'Name written in it '), dots: 36),
    FormatField('right_name', Txt('सही नाम', 'Correct name'), dots: 36),
  ],
  points: const [
    'यह कि मेरे {doc1} में मेरा नाम {name1} अंकित है।',
    'यह कि मेरे {doc2} में मेरा नाम {name2} अंकित है।',
    'यह कि उक्त दोनों नाम मेरे ही हैं तथा दोनों नाम एक ही व्यक्ति के हैं।',
    'यह कि मेरा सही नाम {right_name} है और भविष्य में मुझे इसी नाम से जाना व पहचाना जाये।',
  ],
);

final _lostDocument = _draft(
  id: 'lost-document',
  group: FormatGroup.other,
  title: const Txt('दस्तावेज़ खो जाने पर', 'Lost document'),
  keywords: 'gum kho lost duplicate marksheet डुप्लीकेट अंकतालिका गुम',
  subject: 'दस्तावेज़ खो जाने पर दूसरी प्रति हेतु',
  fields: const [
    FormatField('doc', Txt('कौन सा दस्तावेज़', 'Which document'), dots: 32),
    FormatField('doc_no', Txt('उसका नंबर', 'Its number'), dots: 28),
    FormatField('lost_on', Txt('कब खोया (दिनांक)', 'Lost on (date)'), dots: 18),
    FormatField('lost_at', Txt('कहाँ खोया', 'Lost at'), dots: 32),
  ],
  points: const [
    'यह कि मेरा मूल दस्तावेज़ {doc} जिसका क्रमांक {doc_no} है, दिनांक {lost_on} को {lost_at} में कहीं खो गया है।',
    'यह कि काफी तलाश करने पर भी उक्त दस्तावेज़ नहीं मिला है।',
    'यह कि उक्त दस्तावेज़ मैंने किसी के पास गिरवी या जमानत के रूप में नहीं रखा है और न ही किसी सरकारी विभाग द्वारा जब्त किया गया है।',
    'यह कि मुझे उक्त दस्तावेज़ की दूसरी प्रति (डुप्लीकेट) की आवश्यकता है।',
    'यह कि मूल दस्तावेज़ मिल जाने पर मैं उसे संबंधित कार्यालय में जमा करवा [दूँगा|दूँगी] तथा दूसरी प्रति का दुरुपयोग नहीं [करूँगा|करूँगी]।',
  ],
);

final _gapYear = _draft(
  id: 'gap-year',
  group: FormatGroup.other,
  title: const Txt('पढ़ाई में गैप', 'Gap in studies'),
  keywords: 'gap certificate year college admission scholarship गैप छात्रवृत्ति',
  subject: 'शिक्षा में अन्तराल (गैप) हेतु',
  fields: const [
    FormatField('last_class', Txt('आखिरी पास कक्षा', 'Last class passed'), dots: 24),
    FormatField('last_year', Txt('किस वर्ष में', 'In which year'), dots: 12),
    FormatField('last_school', Txt('स्कूल / कॉलेज', 'School / college'), dots: 40),
    FormatField('gap', Txt('गैप का सत्र', 'Gap session'), hint: '2024-25 से 2025-26', dots: 24),
    FormatField('reason', Txt('गैप का कारण', 'Reason for the gap'), dots: 50),
    FormatField('next', Txt('अब कहाँ प्रवेश', 'Admission now in'), dots: 40),
  ],
  points: const [
    'यह कि मैंने {last_class} की परीक्षा वर्ष {last_year} में {last_school} से उत्तीर्ण की है।',
    'यह कि सत्र {gap} में {reason} के कारण मैं नियमित अध्ययन नहीं कर [सका|सकी]।',
    'यह कि उक्त अवधि में मैंने किसी भी विद्यालय, महाविद्यालय या संस्था में प्रवेश नहीं लिया और न ही किसी प्रकार की छात्रवृत्ति प्राप्त की है।',
    'यह कि उक्त अवधि में मैं किसी आपराधिक या समाज विरोधी गतिविधि में शामिल नहीं [रहा|रही]।',
    'यह कि मैं यह शपथ पत्र {next} में प्रवेश/आवेदन हेतु प्रस्तुत कर [रहा|रही] हूँ।',
  ],
);

final _unmarried = _draft(
  id: 'unmarried',
  group: FormatGroup.family,
  title: const Txt('अविवाहित होने का', 'Unmarried status'),
  keywords: 'avivahit unmarried single kunwara job scheme',
  subject: 'अविवाहित होने बाबत',
  fields: const [FormatField('dob', Txt('जन्म दिनांक', 'Date of birth'), dots: 20), FormatField('purpose', Txt('किस काम के लिए', 'Needed for'), dots: 40)],
  points: const [
    'यह कि मेरी जन्म दिनांक {dob} है।',
    'यह कि मैं आज दिनांक तक [अविवाहित|अविवाहिता] हूँ तथा मेरा किसी के साथ विवाह नहीं हुआ है।',
    'यह कि मैं यह शपथ पत्र {purpose} हेतु प्रस्तुत कर [रहा|रही] हूँ।',
    'यह कि उक्त तथ्य असत्य पाये जाने पर मैं स्वयं जिम्मेदार [रहूँगा|रहूँगी]।',
  ],
);

final _marriage = _draft(
  id: 'marriage',
  group: FormatGroup.family,
  title: const Txt('विवाह पंजीयन (वर या वधू)', 'Marriage registration (groom or bride)'),
  keywords: 'vivah marriage registration shadi शादी',
  subject: 'विवाह पंजीयन हेतु',
  note: const Txt('वर और वधू, दोनों का अलग-अलग बनाएँ।', 'Make one each for the groom and the bride.'),
  fields: const [
    FormatField('dob', Txt('जन्म दिनांक', 'Date of birth'), dots: 20),
    FormatField('spouse', Txt('पति / पत्नी का नाम', "Spouse's name"), dots: 36),
    FormatField('spouse_father', Txt('पति / पत्नी के पिता का नाम', "Spouse's father's name"), dots: 36),
    FormatField('spouse_address', Txt('पति / पत्नी का पता (विवाह से पहले)', "Spouse's address before marriage"), dots: 50),
    FormatField('married_on', Txt('विवाह दिनांक', 'Date of marriage'), dots: 18),
    FormatField('married_at', Txt('विवाह स्थल', 'Place of marriage'), dots: 40),
  ],
  points: const [
    'यह कि मेरी जन्म दिनांक {dob} है।',
    'यह कि मेरा विवाह {spouse} [पुत्री|पुत्र] श्री {spouse_father} निवासी {spouse_address} के साथ दिनांक {married_on} को {married_at} में रीति-रिवाज के अनुसार सम्पन्न हुआ है।',
    'यह कि विवाह के समय वर की आयु 21 वर्ष व वधू की आयु 18 वर्ष से कम नहीं थी।',
    'यह कि विवाह के समय हम दोनों में से किसी का भी कोई अन्य जीवित पति/पत्नी नहीं था।',
    'यह कि हम दोनों कानून में निषिद्ध रिश्ते में नहीं आते हैं।',
    'यह कि उक्त विवाह का पंजीयन इससे पहले कहीं भी नहीं करवाया गया है।',
  ],
);

final _heirs = _draft(
  id: 'heirs',
  group: FormatGroup.family,
  title: const Txt('वारिसान का', 'Legal heirs'),
  keywords: 'varis waris heirs namantaran death virasat नामांतरण विरासत मृत्यु उत्तराधिकारी',
  subject: 'मृतक के वारिसान बाबत',
  note: const Txt(
    'वारिसों की टेबल Word में या प्रिंट पर भरें। बेटी और पत्नी सहित हर वारिस का नाम लिखें।',
    'Fill the table of heirs in Word or on the print. List every heir, daughters and wife included.',
  ),
  fields: const [
    FormatField('dead', Txt('मृतक का नाम', "Deceased's name"), dots: 36),
    FormatField('dead_father', Txt('मृतक के पिता / पति का नाम', "Deceased's father's / husband's name"), dots: 36),
    FormatField('died_on', Txt('मृत्यु दिनांक', 'Date of death'), dots: 18),
    FormatField('kin', Txt('मृतक से मेरा संबंध', 'My relation to the deceased'), dots: 20),
    FormatField('purpose', Txt('किस काम के लिए', 'Needed for'), dots: 40),
  ],
  points: const [
    'यह कि श्री/श्रीमती {dead} पुत्र/पुत्री/पत्नी श्री {dead_father} का देहान्त दिनांक {died_on} को हो गया है।',
    'यह कि मृतक से मेरा संबंध {kin} का है।',
    'यह कि मृतक के सभी जायज वारिसान का विवरण नीचे दी गई सारणी में है, इनके अलावा मृतक का अन्य कोई वारिस नहीं है।',
    'यह कि मैंने किसी भी वारिस का नाम नहीं छिपाया है।',
    'यह कि मैं यह शपथ पत्र {purpose} हेतु प्रस्तुत कर [रहा|रही] हूँ।',
  ],
);

final _electricity = _draft(
  id: 'electricity',
  group: FormatGroup.other,
  title: const Txt('बिजली कनेक्शन', 'Electricity connection'),
  keywords: 'bijli light electricity connection discom jvvnl avvnl jdvvnl बिजली',
  subject: 'नये विद्युत कनेक्शन हेतु',
  fields: const [
    FormatField('place', Txt('मकान / दुकान का पता', 'Address of the house or shop'), dots: 50),
    FormatField('use', Txt('कनेक्शन किस काम का', 'Kind of connection'), hint: 'घरेलू / व्यावसायिक / कृषि', dots: 20),
  ],
  points: const [
    'यह कि {place} पर स्थित परिसर मेरे स्वामित्व व कब्जे में है तथा इस पर कोई विवाद नहीं है।',
    'यह कि मुझे उक्त परिसर में {use} विद्युत कनेक्शन की आवश्यकता है।',
    'यह कि उक्त परिसर में पहले से कोई विद्युत कनेक्शन नहीं है तथा मेरे नाम या इस परिसर पर विद्युत विभाग की कोई राशि बकाया नहीं है।',
    'यह कि मैं विद्युत विभाग के सभी नियमों का पालन [करूँगा|करूँगी]।',
    'यह कि भविष्य में स्वामित्व संबंधी कोई विवाद होने पर उसकी जिम्मेदारी मेरी स्वयं की होगी तथा विभाग कनेक्शन काट सकेगा।',
  ],
);

/// The heirs' table goes right after the sworn points.
final _heirsWithTable = _heirs.withBody([
  for (final b in _heirs.body) ...[
    b,
    if (b is DocPara && b.text.startsWith('5. ')) ...const [
      DocTable(
        [
          ['क्र.सं.', 'वारिस का नाम', 'मृतक से संबंध', 'उम्र', 'पता'],
          ['', '', '', '', ''],
          ['', '', '', '', ''],
          ['', '', '', '', ''],
          ['', '', '', '', ''],
          ['', '', '', '', ''],
          ['', '', '', '', ''],
        ],
        widths: [0.09, 0.29, 0.2, 0.1, 0.32],
      ),
      DocPara('', spaceAfter: 24),
    ],
  ],
]);

/// All of the above, in the order the catalogue shows them.
final affidavits = <DocFormat>[
  _rationAdd,
  _rationRemove,
  _rationCancel,
  _foodSecurity,
  _residenceAdult,
  _residenceMinor,
  _residenceWife,
  _casteObc,
  _casteScSt,
  _casteGeneral,
  _minority,
  _income,
  _pensionIncome,
  _birthLate,
  _birthWitness,
  _marriage,
  _unmarried,
  _heirsWithTable,
  _nameDifference,
  _lostDocument,
  _gapYear,
  _electricity,
];
