/// Kruti Dev 010 ⇄ Unicode Devanagari.
///
/// The character table is adapted from @kovapdf/krutidev-unicode
/// (MIT License, Copyright (c) 2026 KovaPDF). The conversion algorithm
/// (greedy matching plus reordering of ि and reph) is our own.
library;

const _mI = ''; // ि placed before its cluster in Kruti Dev
const _mIAn = ''; // िं
const _mReph = ''; // र् written after its syllable in Kruti Dev
const _halant = '्';
const _nukta = '़';

const Map<String, String> _full = {
  'd': 'क',
  'x': 'ग',
  'Ä': 'घ',
  '³': 'ङ',
  'p': 'च',
  'N': 'छ',
  't': 'ज',
  '>': 'झ',
  '¥': 'ञ',
  'V': 'ट',
  'B': 'ठ',
  'M': 'ड',
  '<': 'ढ',
  'r': 'त',
  'n': 'द',
  'u': 'न',
  'i': 'प',
  'Q': 'फ',
  'c': 'ब',
  'e': 'म',
  ';': 'य',
  'j': 'र',
  'y': 'ल',
  'G': 'ळ',
  'o': 'व',
  'l': 'स',
  'g': 'ह',
  'Ò': 'भ',
};

/// Half forms. "X" + "k" is the full consonant.
const Map<String, String> _half = {
  'D': 'क',
  '[': 'ख',
  'X': 'ग',
  '?': 'घ',
  'P': 'च',
  'T': 'ज',
  '÷': 'झ',
  'Ö': 'झ',
  '.': 'ण',
  'R': 'त',
  'F': 'थ',
  '/': 'ध',
  'è': 'ध',
  'Ë': 'ध',
  'U': 'न',
  'I': 'प',
  '¶': 'फ',
  'C': 'ब',
  'H': 'भ',
  'E': 'म',
  '¸': 'य',
  'Y': 'ल',
  'O': 'व',
  "'": 'श',
  'Ü': 'श',
  '"': 'ष',
  'L': 'स',
  'º': 'ह',
  '‘': 'ष',
  '’': 'ष',
  '“': 'श',
  '”': 'श',
  '{': 'क्ष',
  'Ù': 'त्त',
  'Ÿ': 'त्त',
  '«': 'त्र',
  '™': 'न्न',
};

const Map<String, String> _lig = {
  'K': 'ज्ञ',
  'J': 'श्र',
  '=': 'त्र',
  ')': 'द्ध',
  '|': 'द्य',
  '}': 'द्व',
  'ô': 'क्क',
  'ä': 'क्त',
  'Ø': 'क्र',
  'ç': 'प्र',
  'Á': 'प्र',
  'Ý': 'फ्र',
  'æ': 'द्र',
  'í': 'द्द',
  'Ì': 'द्द',
  'ê': 'ट्ट',
  'Í': 'ट्ट',
  'ë': 'ट्ठ',
  'Î': 'ट्ठ',
  'ì': 'ड्ड',
  'Ï': 'ड्ड',
  'ï': 'ड्ढ',
  'Ô': 'ड्ढ',
  'é': 'न्न',
  'à': 'ह्न',
  'á': 'ह्य',
  'ã': 'ह्म',
  'â': 'हृ',
  'Ñ': 'कृ',
  '#': 'रु',
  ':': 'रू',
  'z': '्र',
  'ª': '्र',
  'î': '्य',
  'Ó': '्य',
};

const Map<String, String> _vowels = {
  'v': 'अ',
  'vk': 'आ',
  'b': 'इ',
  'bZ': 'ई',
  'Ã': 'ई',
  'b±': 'ईं',
  'm': 'उ',
  'Å': 'ऊ',
  '_': 'ऋ',
  ',': 'ए',
  ',s': 'ऐ',
  'vks': 'ओ',
  'vkS': 'औ',
  'vkW': 'ऑ',
  'v‚': 'ऑ',
  ',W': 'ऍ',
};

const Map<String, String> _signs = {
  'k': 'ा',
  'f': _mI,
  'h': 'ी',
  'q': 'ु',
  'w': 'ू',
  '`': 'ृ',
  's': 'े',
  'S': 'ै',
  'ks': 'ो',
  'kS': 'ौ',
  'W': 'ॅ',
  '‚': 'ॉ',
  'a': 'ं',
  '¡': 'ँ',
  'Z': _mReph,
  '~': _halant,
  '+': _nukta,
  'Æ': 'र्$_mI',
  'É': 'र्$_mIAn',
  'Ç': _mIAn,
  'È': 'ीं',
  '±': '$_mRephं',
  'Ê': 'ी$_mReph',
};

const Map<String, String> _other = {
  'å': '०',
  'ƒ': '१',
  '„': '२',
  '…': '३',
  '†': '४',
  '‡': '५',
  'ˆ': '६',
  '‰': '७',
  'Š': '८',
  '‹': '९',
  'A': '।',
  'AA': '॥',
  '-': '.',
  '&': '-',
  ']': ',',
  '\\': '?',
  '(': ';',
  '@': '/',
  '¼': '(',
  '½': ')',
  '¿': '{',
  'À': '}',
  '¾': '=',
  '^': '‘',
  '*': '’',
  'Þ': '“',
  'ß': '”',
  '·': 'ऽ',
  '•': 'ऽ',
  'Œ': '॰',
  'ñ': '॰',
};

final Map<String, String> _k2u = () {
  final m = <String, String>{};
  m.addAll(_full);
  _half.forEach((k, v) {
    m[k] = '$v$_halant';
    m['${k}k'] = v;
  });
  m
    ..addAll(_lig)
    ..addAll(_vowels)
    ..addAll(_signs)
    ..addAll(_other);
  return m;
}();

final int _kMaxKey = _k2u.keys.fold(1, (a, k) => k.length > a ? k.length : a);

bool _isConsonant(String ch) {
  if (ch.isEmpty) return false;
  final c = ch.codeUnitAt(0);
  return (c >= 0x0915 && c <= 0x0939) || (c >= 0x0958 && c <= 0x095F);
}

bool _isDependent(String ch) {
  if (ch.isEmpty) return false;
  final c = ch.codeUnitAt(0);
  return (c >= 0x093E && c <= 0x094C) || c == 0x0901 || c == 0x0902 || c == 0x0903 || c == 0x0962 || c == 0x0963 || c == 0x093C;
}

/// Words that end in a visarga: अतः, पुनः, प्रातः, स्वतः, क्रमशः and so on.
final _endsInVisarga = RegExp(r'(^|[^\u0900-\u097F])(अत|पुन|प्रात|स्वत|मूलत|पूर्णत|अंशत|अन्तत|अंतत|विशेषत|सामान्यत|मुख्यत|सम्भवत|संभवत|क्रमश|शब्दश|अक्षरश)$');

/// Kruti Dev has one key, %, for the colon and for the visarga (ः). It is a
/// visarga inside a word (दुःख) and at the end of a few words, else a colon.
String _dots(List<String> before, String input, int at) {
  final next = at + 1 < input.length ? _k2u[input[at + 1]] ?? '' : '';
  final last = before.isEmpty ? '' : before.last;
  final afterLetter = _isConsonant(last) || _isDependent(last);
  if (afterLetter && next.isNotEmpty && _isConsonant(next[0])) return 'ः';
  return _endsInVisarga.hasMatch(before.join().replaceAll(_mReph, '')) ? 'ः' : ':';
}

/// Converts Kruti Dev 010 text (as typed with that font) to Unicode.
String krutiToUnicode(String input) {
  // 1. Greedy longest match.
  final out = <String>[];
  var i = 0;
  while (i < input.length) {
    var matched = false;
    for (var len = _kMaxKey; len >= 1; len--) {
      if (i + len > input.length) continue;
      final key = input.substring(i, i + len);
      final v = _k2u[key];
      if (v != null) {
        out.addAll(v.split(''));
        i += len;
        matched = true;
        break;
      }
    }
    if (!matched) {
      out.add(input[i] == '%' ? _dots(out, input, i) : input[i]);
      i++;
    }
  }

  // 2. Move ि (and िं) after the consonant cluster that follows it.
  final a = <String>[];
  for (var j = 0; j < out.length; j++) {
    final ch = out[j];
    if (ch == _mI || ch == _mIAn) {
      var k = j + 1;
      final cluster = <String>[];
      while (k < out.length) {
        if (_isConsonant(out[k])) {
          cluster.add(out[k]);
          k++;
          if (k < out.length && out[k] == _nukta) cluster.add(out[k++]);
          if (k + 1 < out.length && out[k] == _halant && _isConsonant(out[k + 1])) {
            cluster.add(out[k++]);
            continue;
          }
          break;
        } else {
          break;
        }
      }
      a.addAll(cluster);
      a.add('ि');
      if (ch == _mIAn) a.add('ं');
      j = k - 1;
    } else {
      a.add(ch);
    }
  }

  // 3. Move reph to the start of the syllable before it.
  final b = <String>[];
  for (final ch in a) {
    if (ch != _mReph) {
      b.add(ch);
      continue;
    }
    var k = b.length - 1;
    while (k >= 0 && _isDependent(b[k])) {
      k--;
    }
    while (k >= 0 && _isConsonant(b[k])) {
      if (k >= 2 && b[k - 1] == _halant && _isConsonant(b[k - 2])) {
        k -= 2;
      } else {
        break;
      }
    }
    if (k < 0) k = 0;
    b.insertAll(k, ['र', _halant]);
  }
  return b.join();
}

final Map<String, String> _u2k = () {
  final m = <String, String>{};
  void put(String u, String k) => m.putIfAbsent(u, () => k);
  _full.forEach((k, v) => put(v, k));
  _half.forEach((k, v) {
    put('$v$_halant', k);
    put(v, '${k}k');
  });
  _lig.forEach((k, v) => put(v, k));
  _vowels.forEach((k, v) => put(v, k));
  _signs.forEach((k, v) {
    if (!v.contains(_mI) && !v.contains(_mIAn) && !v.contains(_mReph)) put(v, k);
  });
  _other.forEach((k, v) => put(v, k));
  put(':', '%');
  put('ः', '%');
  return m;
}();

final int _uMaxKey = _u2k.keys.fold(1, (a, k) => k.length > a ? k.length : a);

/// Converts Unicode Devanagari to Kruti Dev 010 key sequences.
String unicodeToKruti(String input) {
  var s = input.split('');

  // 1. Reph: र् + cluster + signs  →  cluster + signs + Z
  final r = <String>[];
  for (var i = 0; i < s.length; i++) {
    if (s[i] == 'र' && i + 2 < s.length && s[i + 1] == _halant && _isConsonant(s[i + 2])) {
      var k = i + 2;
      while (k + 2 < s.length && s[k + 1] == _halant && _isConsonant(s[k + 2])) {
        k += 2;
      }
      k++;
      while (k < s.length && _isDependent(s[k])) {
        k++;
      }
      r.addAll(s.sublist(i + 2, k));
      r.add(_mReph);
      i = k - 1;
    } else {
      r.add(s[i]);
    }
  }
  s = r;

  // 2. ि: cluster + ि  →  ि + cluster
  final f = <String>[];
  for (var i = 0; i < s.length; i++) {
    if (s[i] == 'ि') {
      var k = f.length - 1;
      if (k >= 0 && f[k] == _nukta) k--;
      while (k >= 2 && f[k - 1] == _halant && _isConsonant(f[k - 2])) {
        k -= 2;
      }
      if (k < 0) k = 0;
      f.insert(k, _mI);
    } else {
      f.add(s[i]);
    }
  }
  s = f;

  // 3. Greedy longest match back to Kruti keys.
  final buf = StringBuffer();
  var i = 0;
  while (i < s.length) {
    if (s[i] == _mI) {
      buf.write('f');
      i++;
      continue;
    }
    if (s[i] == _mReph) {
      buf.write('Z');
      i++;
      continue;
    }
    // Consonant + ्र with no ready ligature: full form + z (e.g. ग्र → xz).
    if (_isConsonant(s[i]) &&
        i + 2 < s.length &&
        s[i + 1] == _halant &&
        s[i + 2] == 'र' &&
        !_u2k.containsKey(s.sublist(i, i + 3).join()) &&
        _u2k.containsKey(s[i])) {
      buf.write('${_u2k[s[i]]}z');
      i += 3;
      continue;
    }
    var matched = false;
    for (var len = _uMaxKey; len >= 1; len--) {
      if (i + len > s.length) continue;
      final key = s.sublist(i, i + len).join();
      final v = _u2k[key];
      if (v != null) {
        buf.write(v);
        i += len;
        matched = true;
        break;
      }
    }
    if (!matched) {
      if (_isConsonant(s[i]) && i + 1 < s.length && s[i + 1] == _halant) {
        buf.write('${_u2k[s[i]] ?? s[i]}~');
        i += 2;
      } else {
        buf.write(s[i]);
        i++;
      }
    }
  }
  return buf.toString();
}
