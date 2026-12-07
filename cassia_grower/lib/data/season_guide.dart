/// The growing regions and crop calendar behind the Season Guide
/// ("What to grow now").
///
/// Pakistan is split into climate regions — clusters of districts that share a
/// season and soil — grouped under their province(s). Each region carries a
/// crop → sowing-months map, so the detail screen can show what to sow now,
/// next month, and the full crop calendar for that area.
///
/// Region names, province tags and district names are geographic data, like
/// the weather picker's districts, so they are not translated (screens wrap
/// them with `s.data`). Crop names are shown in English too, as in the
/// approved v5 reference.
library;

/// One crop in the calendar: an emoji, its English name, and whether Cassia
/// sells seeds for it (shown with a "Cassia seeds" shortcut to the Shop).
class SeasonCrop {
  const SeasonCrop(this.emoji, this.name, {this.sold = false});

  final String emoji;
  final String name;

  /// True when Cassia Seed sells this crop — the row then offers a shortcut
  /// to the Shop, filtered to that crop.
  final bool sold;
}

/// Every crop the guide knows, by short key. The key is what each region's
/// [GrowRegion.crops] map refers to.
const seasonCrops = <String, SeasonCrop>{
  'ok': SeasonCrop('🌿', 'Okra', sold: true),
  'to': SeasonCrop('🍅', 'Tomato', sold: true),
  'ch': SeasonCrop('🌶️', 'Chilli', sold: true),
  'bg': SeasonCrop('🥬', 'Bitter gourd', sold: true),
  'br': SeasonCrop('🍆', 'Brinjal', sold: true),
  'cu': SeasonCrop('🥒', 'Cucumber', sold: true),
  'go': SeasonCrop('🥬', 'Gourds', sold: true),
  'pe': SeasonCrop('🫛', 'Peas', sold: true),
  'ca': SeasonCrop('🥕', 'Carrot', sold: true),
  'pa': SeasonCrop('🌾', 'Rice (Paddy)', sold: true),
  'wh': SeasonCrop('🌾', 'Wheat'),
  'co': SeasonCrop('☁️', 'Cotton'),
  'ma': SeasonCrop('🌽', 'Maize'),
  'su': SeasonCrop('🎋', 'Sugarcane'),
  'po': SeasonCrop('🥔', 'Potato'),
  'on': SeasonCrop('🧅', 'Onion'),
  'gr': SeasonCrop('🫘', 'Chickpea (Gram)'),
  'mu': SeasonCrop('🫘', 'Mung bean'),
  'wm': SeasonCrop('🍉', 'Watermelon'),
  'gu': SeasonCrop('🌱', 'Guar'),
  'ba': SeasonCrop('🌾', 'Bajra (Pearl millet)'),
  'se': SeasonCrop('🌱', 'Sesame'),
  'gn': SeasonCrop('🥜', 'Groundnut'),
  'by': SeasonCrop('🌾', 'Barley'),
  'cf': SeasonCrop('🥦', 'Cauliflower'),
  'cb': SeasonCrop('🥬', 'Cabbage'),
  'sp': SeasonCrop('🥬', 'Spinach'),
  'ra': SeasonCrop('🌱', 'Radish'),
};

/// One growing region: a cluster of districts under one or more provinces,
/// with its crop calendar.
class GrowRegion {
  const GrowRegion({
    required this.name,
    required this.provinces,
    required this.districts,
    required this.crops,
  });

  /// The region's name, e.g. "Karachi & Coastal Sindh".
  final String name;

  /// The province(s) it falls under — usually one, but two where an area
  /// straddles a boundary (Potohar sits in both Punjab and Islamabad). The
  /// first is shown first on the card's tag.
  final List<String> provinces;

  /// The districts the region covers.
  final List<String> districts;

  /// Crop key → the months (1–12) that crop is sown in this region. Iteration
  /// order is the order crops are shown in "All crops for this area".
  final Map<String, List<int>> crops;

  /// The tag shown under the region's name, e.g. "Sindh" or
  /// "Punjab · Islamabad".
  String get provinceLabel => provinces.join(' · ');

  /// The districts as one line, e.g. "Karachi, Thatta, Sujawal, Badin".
  String get districtLine => districts.join(', ');

  /// True when [query] (already lower-cased) matches the region's name, its
  /// province tag or any of its districts.
  bool matches(String query) {
    if (query.isEmpty) return true;
    if (name.toLowerCase().contains(query)) return true;
    if (provinceLabel.toLowerCase().contains(query)) return true;
    for (final d in districts) {
      if (d.toLowerCase().contains(query)) return true;
    }
    return false;
  }
}

/// The provinces offered as filter chips, in the order they are shown (the
/// "All" chip is added by the screen ahead of these).
const seasonGuideProvinces = <String>[
  'Sindh',
  'Punjab',
  'Islamabad',
  'Khyber Pakhtunkhwa',
  'Balochistan',
  'Gilgit-Baltistan',
  'Azad Kashmir',
];

// --- Climate profiles: a base crop calendar each region starts from -------
//
// A region is usually one of these, with a few local tweaks ([_zc]). The key
// order here sets the order crops appear in "All crops for this area".
const _pf = <String, Map<String, List<int>>>{
  'hot': {
    'ok': [2, 3, 6, 7], 'to': [8, 9, 10], 'ch': [1, 2, 3], //
    'bg': [2, 3, 6, 7], 'br': [1, 2, 7, 8], 'cu': [2, 3, 8, 9],
    'go': [2, 3, 6, 7], 'pa': [5, 6], 'co': [4, 5], 'wh': [11, 12],
    'su': [2, 3, 9, 10], 'pe': [10, 11], 'ca': [9, 10, 11], 'on': [10, 11],
    'cb': [9, 10, 11], 'sp': [10, 11, 12], 'ra': [9, 10, 11],
  },
  'pun': {
    'pa': [5, 6], 'wh': [11], 'ma': [2, 3, 7, 8], 'su': [2, 3, 9], //
    'co': [4, 5], 'po': [9, 10, 1], 'to': [12, 1, 7, 8], 'ok': [2, 3, 6, 7],
    'ch': [1, 2, 3], 'bg': [2, 3, 6, 7], 'cu': [2, 3, 8], 'pe': [10, 11],
    'ca': [9, 10, 11], 'on': [10, 11], 'cf': [8, 9], 'cb': [9, 10, 11],
    'sp': [10, 11, 12], 'ra': [9, 10, 11],
  },
  'kp': {
    'wh': [11], 'ma': [3, 7], 'su': [2, 3], 'to': [1, 2, 7], //
    'ok': [3, 4, 5, 6], 'ch': [2, 3], 'bg': [3, 4, 6], 'cu': [3, 4, 8],
    'br': [2, 3, 7], 'pe': [10, 11], 'po': [9, 10, 2], 'ca': [9, 10],
    'on': [10, 11], 'cf': [8, 9], 'cb': [9, 10], 'sp': [10, 11], 'ra': [9, 10],
  },
  'hill': {
    'ma': [4, 5], 'po': [3, 4], 'to': [4, 5], 'ok': [5, 6], //
    'pe': [3, 4, 9], 'ca': [3, 4, 8, 9], 'wh': [10, 11], 'on': [3, 4],
    'cu': [4, 5], 'ch': [4, 5], 'br': [4, 5], 'cf': [3, 4, 7],
    'cb': [3, 4, 7], 'sp': [3, 4, 9], 'ra': [3, 4, 8],
  },
  'high': {
    'po': [4, 5], 'wh': [3, 4, 10], 'by': [3, 4, 10], 'pe': [4, 5], //
    'ca': [4, 5], 'on': [4], 'cb': [4, 5], 'sp': [4, 5],
  },
  'arid': {
    'gu': [6, 7], 'ba': [6, 7], 'se': [6, 7], 'mu': [6, 7], 'wm': [2, 3],
  },
  'rain': {
    'wh': [10, 11], 'gr': [10, 11], 'gn': [5, 6], 'ma': [7], 'mu': [7], //
    'ok': [4, 5, 6], 'to': [2, 3], 'ch': [2, 3], 'pe': [10, 11],
    'ca': [9, 10], 'po': [2, 3], 'on': [10, 11], 'sp': [10, 11],
  },
  'bhi': {
    'wh': [10, 11], 'po': [3, 4], 'on': [3, 4], 'ca': [3, 4, 8], //
    'to': [4, 5], 'pe': [2, 3], 'ma': [5, 6], 'cb': [4, 5], 'sp': [3, 4, 9],
  },
};

/// Clones a climate profile and applies local tweaks: a non-null value
/// replaces (or adds) that crop's months; a null value drops the crop. New
/// crops are appended after the profile's, keeping the display order.
Map<String, List<int>> _zc(String base,
    [Map<String, List<int>?> overrides = const {}]) {
  final out = <String, List<int>>{
    for (final e in _pf[base]!.entries) e.key: e.value,
  };
  overrides.forEach((k, v) {
    if (v == null) {
      out.remove(k);
    } else {
      out[k] = v;
    }
  });
  return out;
}

/// Every growing region, grouped by province in chip order.
final seasonGuideRegions = <GrowRegion>[
  // ------------------------------------------------------------- Sindh
  GrowRegion(
    name: 'Karachi & Coastal Sindh',
    provinces: ['Sindh'],
    districts: ['Karachi', 'Thatta', 'Sujawal', 'Badin'],
    crops: _zc('hot', {'wm': [1, 2, 3]}),
  ),
  GrowRegion(
    name: 'Hyderabad & Lower Indus',
    provinces: ['Sindh'],
    districts: [
      'Hyderabad',
      'Jamshoro',
      'Tando Allahyar',
      'Tando Muhammad Khan',
      'Matiari',
    ],
    crops: _zc('hot', {'wm': [1, 2, 3], 'ma': [2, 3, 7, 8]}),
  ),
  GrowRegion(
    name: 'Mirpurkhas, Sanghar & Nawabshah',
    provinces: ['Sindh'],
    districts: [
      'Mirpurkhas',
      'Sanghar',
      'Shaheed Benazirabad',
      'Naushahro Feroze',
    ],
    crops: _zc('hot', {'ma': [2, 3, 7, 8], 'gr': [10, 11]}),
  ),
  GrowRegion(
    name: 'Upper Sindh (Sukkur, Larkana, Dadu)',
    provinces: ['Sindh'],
    districts: [
      'Sukkur',
      'Khairpur',
      'Larkana',
      'Shikarpur',
      'Jacobabad',
      'Kashmore',
      'Ghotki',
      'Dadu',
      'Qambar Shahdadkot',
    ],
    crops: _zc('hot', {'ma': [2, 3, 7, 8], 'gr': [10, 11]}),
  ),
  GrowRegion(
    name: 'Thar & Nara Desert (rainfed)',
    provinces: ['Sindh'],
    districts: ['Tharparkar', 'Umerkot'],
    crops: _zc('arid'),
  ),

  // ------------------------------------------------------------- Punjab
  GrowRegion(
    name: 'Lahore, Gujranwala & Sialkot',
    provinces: ['Punjab'],
    districts: [
      'Lahore',
      'Kasur',
      'Sheikhupura',
      'Nankana Sahib',
      'Gujranwala',
      'Gujrat',
      'Sialkot',
      'Narowal',
      'Hafizabad',
      'Mandi Bahauddin',
      'Wazirabad',
    ],
    crops: _zc('pun', {'co': null}),
  ),
  GrowRegion(
    name: 'Faisalabad, Sargodha & Sahiwal',
    provinces: ['Punjab'],
    districts: [
      'Faisalabad',
      'Jhang',
      'Toba Tek Singh',
      'Chiniot',
      'Sargodha',
      'Sahiwal',
      'Okara',
      'Pakpattan',
    ],
    crops: _zc('pun', {'pa': null}),
  ),
  GrowRegion(
    name: 'Multan, Bahawalpur & Khanewal',
    provinces: ['Punjab'],
    districts: [
      'Multan',
      'Khanewal',
      'Lodhran',
      'Vehari',
      'Bahawalpur',
      'Bahawalnagar',
      'Rahim Yar Khan',
    ],
    crops: _zc('pun', {'pa': null}),
  ),
  GrowRegion(
    name: 'Dera Ghazi Khan & Rajanpur',
    provinces: ['Punjab'],
    districts: ['Dera Ghazi Khan', 'Rajanpur', 'Muzaffargarh'],
    crops: _zc('pun', {'pa': null, 'su': null}),
  ),
  GrowRegion(
    name: 'Thal & Cholistan (sandy, rainfed)',
    provinces: ['Punjab'],
    districts: ['Layyah', 'Bhakkar', 'Mianwali', 'Khushab', 'Cholistan'],
    crops: _zc('arid', {'gr': [10, 11], 'gn': [4, 5], 'wh': [11]}),
  ),
  GrowRegion(
    name: 'Potohar & Islamabad (rainfed)',
    provinces: ['Punjab', 'Islamabad'],
    districts: [
      'Rawalpindi',
      'Islamabad',
      'Attock',
      'Chakwal',
      'Jhelum',
      'Talagang',
    ],
    crops: _zc('rain'),
  ),

  // --------------------------------------------------- Khyber Pakhtunkhwa
  GrowRegion(
    name: 'Peshawar Valley',
    provinces: ['Khyber Pakhtunkhwa'],
    districts: ['Peshawar', 'Mardan', 'Charsadda', 'Nowshera', 'Swabi'],
    crops: _zc('kp'),
  ),
  GrowRegion(
    name: 'Southern KP (Bannu, DI Khan, Kohat)',
    provinces: ['Khyber Pakhtunkhwa'],
    districts: [
      'Bannu',
      'Lakki Marwat',
      'Dera Ismail Khan',
      'Tank',
      'Kohat',
      'Karak',
    ],
    crops: _zc('kp', {'gr': [10, 11], 'gn': [4, 5]}),
  ),
  GrowRegion(
    name: 'Hazara & Galiyat',
    provinces: ['Khyber Pakhtunkhwa'],
    districts: ['Abbottabad', 'Mansehra', 'Haripur', 'Battagram', 'Kohistan'],
    crops: _zc('hill'),
  ),
  GrowRegion(
    name: 'Swat, Dir & Malakand',
    provinces: ['Khyber Pakhtunkhwa'],
    districts: [
      'Swat',
      'Upper Dir',
      'Lower Dir',
      'Shangla',
      'Buner',
      'Malakand',
    ],
    crops: _zc('hill', {'pa': [5, 6]}),
  ),
  GrowRegion(
    name: 'Chitral & High Valleys',
    provinces: ['Khyber Pakhtunkhwa'],
    districts: ['Chitral', 'Upper Chitral', 'Lower Chitral'],
    crops: _zc('high'),
  ),
  GrowRegion(
    name: 'Merged Tribal Districts',
    provinces: ['Khyber Pakhtunkhwa'],
    districts: [
      'Khyber',
      'Bajaur',
      'Mohmand',
      'Orakzai',
      'Kurram',
      'North Waziristan',
      'South Waziristan',
    ],
    crops: _zc('hill', {'ma': [4, 5, 7]}),
  ),

  // --------------------------------------------------------- Balochistan
  GrowRegion(
    name: 'Quetta, Pishin & Ziarat',
    provinces: ['Balochistan'],
    districts: [
      'Quetta',
      'Pishin',
      'Ziarat',
      'Qila Abdullah',
      'Chaman',
      'Mastung',
    ],
    crops: _zc('bhi'),
  ),
  GrowRegion(
    name: 'Zhob, Loralai & Musakhel',
    provinces: ['Balochistan'],
    districts: [
      'Zhob',
      'Loralai',
      'Qila Saifullah',
      'Sherani',
      'Barkhan',
      'Musakhel',
      'Duki',
    ],
    crops: _zc('bhi', {'wh': [9, 10]}),
  ),
  GrowRegion(
    name: 'Kalat, Khuzdar & Chagai',
    provinces: ['Balochistan'],
    districts: ['Kalat', 'Khuzdar', 'Surab', 'Nushki', 'Chagai', 'Kharan'],
    crops: {
      'wh': [10, 11],
      'on': [10, 11],
      'po': [3],
      'wm': [3, 4],
      'ok': [3, 4],
      'to': [3, 4],
      'sp': [10, 11],
    },
  ),
  GrowRegion(
    name: 'Nasirabad & Kachhi Plains',
    provinces: ['Balochistan'],
    districts: [
      'Jaffarabad',
      'Naseerabad',
      'Sohbatpur',
      'Jhal Magsi',
      'Kachhi',
      'Dera Murad Jamali',
    ],
    crops: _zc('hot', {'wh': [11, 12], 'su': null}),
  ),
  GrowRegion(
    name: 'Lasbela & Hub',
    provinces: ['Balochistan'],
    districts: ['Lasbela', 'Hub', 'Uthal', 'Bela'],
    crops: _zc('hot', {'pa': null, 'co': null, 'su': null, 'wm': [1, 2]}),
  ),
  GrowRegion(
    name: 'Makran & Gwadar Coast',
    provinces: ['Balochistan'],
    districts: ['Gwadar', 'Kech (Turbat)', 'Panjgur', 'Awaran', 'Washuk'],
    crops: {
      'ok': [2, 3, 8],
      'to': [9, 10],
      'cu': [2, 3, 9],
      'br': [9, 10],
      'wm': [2, 3],
      'on': [10, 11],
      'wh': [11, 12],
    },
  ),

  // ------------------------------------------------------ Gilgit-Baltistan
  GrowRegion(
    name: 'Gilgit, Hunza & Ghizer',
    provinces: ['Gilgit-Baltistan'],
    districts: ['Gilgit', 'Hunza', 'Nagar', 'Ghizer'],
    crops: _zc('high', {'to': [4, 5], 'ma': [5]}),
  ),
  GrowRegion(
    name: 'Skardu, Astore & Diamer',
    provinces: ['Gilgit-Baltistan'],
    districts: ['Skardu', 'Ghanche', 'Shigar', 'Kharmang', 'Astore', 'Diamer'],
    crops: _zc('high', {'wh': [4, 5, 9], 'by': [4, 5], 'cb': null, 'sp': null}),
  ),

  // ---------------------------------------------------------- Azad Kashmir
  GrowRegion(
    name: 'Muzaffarabad & Neelum Valley',
    provinces: ['Azad Kashmir'],
    districts: ['Muzaffarabad', 'Neelum', 'Hattian Bala'],
    crops: _zc('hill'),
  ),
  GrowRegion(
    name: 'Poonch, Bagh & Kotli',
    provinces: ['Azad Kashmir'],
    districts: ['Bagh', 'Poonch (Rawalakot)', 'Sudhnoti', 'Haveli', 'Kotli'],
    crops: _zc('hill', {'ma': [3, 4, 6], 'po': [2, 3]}),
  ),
  GrowRegion(
    name: 'Mirpur & Bhimber',
    provinces: ['Azad Kashmir'],
    districts: ['Mirpur', 'Bhimber'],
    crops: _zc('kp', {'su': null}),
  ),
];

// --- Month helpers --------------------------------------------------------

const _monthShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

const _monthFull = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// A month number (1–12) as a short English name, e.g. 11 → "Nov".
String monthShort(int m) => _monthShort[(m - 1) % 12];

/// A month number (1–12) as a full English name, e.g. 11 → "November".
String monthFull(int m) => _monthFull[(m - 1) % 12];

/// Formats a set of sowing months as compact ranges, e.g. [2,3,6,7] →
/// "Feb–Mar, Jun–Jul".
String sowingRange(List<int> months) {
  final a = [...months]..sort();
  final out = <String>[];
  var i = 0;
  while (i < a.length) {
    var j = i;
    while (j + 1 < a.length && a[j + 1] == a[j] + 1) {
      j++;
    }
    out.add(i == j ? monthShort(a[i]) : '${monthShort(a[i])}–${monthShort(a[j])}');
    i = j + 1;
  }
  return out.join(', ');
}
