/// The crops a farmer can pick — while registering and, later, when editing
/// their profile. Stored by the English [en] name, shown with its [emoji] and
/// (in a right-to-left language) its Urdu [ur] name.
typedef CropChoice = ({String emoji, String en, String ur});

/// The shared crop list, used by the register wizard and the profile editor so
/// the two always offer the same choices.
const List<CropChoice> kCropChoices = [
  (emoji: '🍅', en: 'Tomato', ur: 'ٹماٹر'),
  (emoji: '🌶️', en: 'Chilli', ur: 'مرچ'),
  (emoji: '🌿', en: 'Okra', ur: 'بھنڈی'),
  (emoji: '🥒', en: 'Cucumber', ur: 'کھیرا'),
  (emoji: '🍆', en: 'Brinjal', ur: 'بینگن'),
  (emoji: '🥬', en: 'Gourds', ur: 'کدو'),
  (emoji: '🫛', en: 'Peas', ur: 'مٹر'),
  (emoji: '🌾', en: 'Paddy', ur: 'دھان'),
  (emoji: '🥕', en: 'Carrot', ur: 'گاجر'),
  (emoji: '🧅', en: 'Onion', ur: 'پیاز'),
  (emoji: '🌱', en: 'Wheat', ur: 'گندم'),
  (emoji: '🧺', en: 'Cotton', ur: 'کپاس'),
];

/// The emoji for a crop stored by its English name, or a seedling if the crop
/// is not one of the known choices.
String cropEmoji(String en) {
  for (final crop in kCropChoices) {
    if (crop.en == en) return crop.emoji;
  }
  return '🌱';
}

/// The label for a stored crop in the current language: its emoji and either
/// the English or the Urdu name.
String cropLabel(String en, {required bool rtl}) {
  for (final crop in kCropChoices) {
    if (crop.en == en) return '${crop.emoji} ${rtl ? crop.ur : crop.en}';
  }
  return en;
}
