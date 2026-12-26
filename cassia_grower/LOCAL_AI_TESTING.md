# Testing the AI Assistant locally (no Blaze plan needed)

Ye guide AI Assistant (sign-in gate, chat, photo diagnosis, roz ki image
quota) **poori tarah local machine par** test karne ke steps deta hai — na
Blaze plan chahiye, na koi charge lagta hai. Sirf Cloud Functions local
emulator par chalti hain; Auth aur Firestore real `cassia-seed` project se
hi connect rehte hain (taake aapka real test farmer account aur real product
catalog use ho sake).

## 1. One-time setup

1. **OpenAI API key banayein**: https://platform.openai.com → API keys →
   Create new secret key. Phir OpenAI account mein thoda billing credit add
   karein (ye OpenAI ka apna billing hai, Firebase se bilkul alag).

2. **`functions/.gitignore` mein `.secret.local` add karein** (key kabhi
   galti se commit na ho, isliye pehle ye):

   ```
   *.secret.local
   ```

3. **`functions/.secret.local` file banayein** (isi naam se, `functions/`
   folder ke andar) aur ye ek line dalein:

   ```
   OPENAI_API_KEY=sk-...yahan apni asli key paste karein...
   ```

   Firebase ka emulator khud is file ko local testing ke liye read kar leta
   hai — ye file kabhi deploy nahi hoti (`firebase.json` isay pehle se
   `ignore` karta hai).

## 2. Emulator start karein

PowerShell mein:

```powershell
cd functions
npm run serve
```

Ye `diagnoseCrop` aur `askCassia` dono functions ko build kar ke local
emulator par chala dega. Terminal mein kuch is tarah ka output aayega jab
sab ready ho:

```
✔  functions: Using OPENAI_API_KEY from functions/.secret.local
✔  functions[us-central1-diagnoseCrop]: http function initialized
✔  functions[us-central1-askCassia]: http function initialized
```

Browser mein `http://localhost:4000` kholein — ye emulator ki apni dashboard
hai, jahan har function call ka live log dikhta hai (OpenAI errors, auth
errors, sab yahan nazar aayenge — test karte waqt isay khula rakhein).

## 3. App ko emulator se connect karein (sirf testing ke liye, temporary)

`lib/main.dart` mein, `Firebase.initializeApp(...)` ke theek baad ye line
add karein:

```dart
FirebaseFunctions.instance.useFunctionsEmulator('localhost', 5001);
```

(`import 'package:cloud_functions/cloud_functions.dart';` upar add karna na
bhoolein agar already nahi hai.)

Aur `lib/config/app_config.dart` mein:

```dart
static bool aiComingSoon = false;   // temporarily, testing ke liye
```

**Yaad rakhein**: ye dono lines sirf local testing ke liye hain — commit/push
karne se pehle dono wapas revert kar dein (`aiComingSoon = true`, aur
`useFunctionsEmulator` wali line hata dein), warna live app bhi emulator se
connect karne ki koshish karega.

## 4. App run karein

```powershell
flutter run -d chrome
```

Auth aur Firestore real project se hi juday hain, is liye ek real test
farmer account use karein (phone number + PIN) — ya app ke andar hi naya
bana lein.

## 5. Test karein

### Test 1 — Sign-in gate
Sign-out state mein AI Assistant tab (🤖, center button) kholein — "Sign in
to use the AI Assistant" wala card dikhna chahiye. Sign in karein — card
gayab ho kar chat aa jani chahiye.

### Test 2 — Text chat
Koi bhi farming sawal type karein, bina photo ke. Real OpenAI se jawab aana
chahiye — ye confirm karta hai key aur auth dono sahi se wire hain.

### Test 3 — Photo diagnosis
📷 se ek photo attach karein aur bhej dein. Diagnosis cards (👁️ What I see,
🎯 Most likely problem, waghera) chat mein inline dikhni chahiye, real OpenAI
vision jawab ke saath.

### Test 4 — Roz ki image quota (4/24 ghante)
4 images bhej kar dekhein (alag messages mein, jaise 1+1+1+1 ya 2+2) — sab
kaamyab honi chahiye. 5wi image usi 24-ghante ke andar bhejne par ye Roman
Urdu message aana chahiye: *"Aaj ki image limit poori ho gayi..."*.

Dobara se quota test karna ho (24 ghante ka wait kiye baghair), to Firebase
Console → Firestore → `farmers/<uid>/imageUsage` collection dhoondh kar us
farmer ke saare docs delete kar dein. `<uid>` emulator ki `localhost:4000`
dashboard ke logs mein, ya farmer ke apne profile mein mil jayega.

### Test 5 — Teeno entry points
In teeno jagah se bhi AI Assistant khulna chahiye, sawal ke saath pehle se
bheja hua:
- Kisi product page se "Ask Cassia about this seed"
- Home ke "Common Problems" se koi sawal
- Season Guide ke kisi region se koi sawal

## 6. Cleanup

Testing khatam hone par:
1. Emulator terminal mein `Ctrl+C` se band karein.
2. `lib/main.dart` se `useFunctionsEmulator` wali line hata dein.
3. `lib/config/app_config.dart` mein `aiComingSoon` wapas `true` kar dein.

Dono revert kiye baghair commit/push na karein.
