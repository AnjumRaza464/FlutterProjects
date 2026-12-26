# Medicine Marketplace — Decisions Needed From Client

Crop Doctor ke naye feature ke liye (disease diagnose hone par matching dawai
app se order karna, jis par Cassia Seed ko commission mile) do business
decisions client se confirm karwane hain. Flow diagrams `MEDICINE_MARKETPLACE_FLOW.md`
me hain.

---

## Decision 1 — Payment & Commission Settlement Model

Order kaise place ho aur commission kaise wasool ho — 3 options:

### Option 1 — Manual (abhi seeds ka jo WhatsApp system hai, wesa hi) — Recommended
Order app se place hota hai, seller ko notify hota hai, seller khud farmer se
price/delivery confirm karta hai. Har order ka commission % seller ki
ledger/balance me likh diya jata hai (jaisa abhi dealer ka balance system
hai), baad me seller se wasool kiya jata hai.

- ✅ Kam development time, koi payment gateway nahi chahiye
- ⚠️ Commission collection manually track karni padegi

### Option 2 — In-app Payment (Online)
Farmer app ke andar hi payment karta hai (JazzCash / EasyPaisa / Card),
commission automatically kat jata hai aur seller ko uska hissa mil jata hai.

- ✅ Pura process automatic, koi manual wasooli nahi
- ⚠️ Payment gateway integrate karna padega — zyada waqt aur cost

### Option 3 — Cash on Delivery
Seller order deliver karta hai aur cash khud collect karta hai. Cassia
periodically (jaise har mahine) seller ko commission ka invoice bhejta hai.

- ✅ Farmer ke liye simple (cash pe pay)
- ⚠️ Commission wasooli ka risk, seller pay na kare to follow-up karna padega

---

## Decision 2 — Medicine Seller Onboarding

Dawai bechne wale (medicine sellers) portal par kaise onboard/register honge
— 3 options:

### Option 1 — Naya "Medicine Seller" account (jaisa abhi Dealer hai) — Recommended
Seller khud apply karta hai apni shop details ke sath, admin panel se
approve/reject hota hai, approval ke baad seller khud apni dawaiyan list kar
sakta hai.

- ✅ Scalable — jitne chahein sellers add ho sakte hain
- ⚠️ Thora development zyada (naya account type, apna dashboard)

### Option 2 — Admin khud list kare
Seller app use nahi karta; Cassia ki team seller se dawaiyan ki detail
collect karke khud admin panel se catalog me add karti hai.

- ✅ Sabse kam development, jaldi launch ho sakta hai
- ⚠️ Har naye product ke liye manually Cassia ki team ko kaam karna padega,
  scale karna mushkil

### Option 3 — Existing Dealers hi dawai bhi bechein
Koi naya seller type nahi; jo dealers pehle se approved hain wohi apni
dawaiyan bhi add kar sakte hain, same account se.

- ✅ Naya onboarding system nahi banana parega
- ⚠️ Sirf unhi dealers tak limited rahega jo dawai bechna chahte hain; bade
  pesticide companies ko alag se onboard nahi kar saktay

---

## Already Confirmed — Diagnosis → Medicine Matching

AI diagnosis ek fixed taxonomy se `productTags` return karega (e.g.
`fungicide-copper-based`, `insecticide-neonicotinoid`); har medicine listing
inhi tags me se select karegi; matching sirf tag + crop intersection hai —
AI khud koi specific brand/product recommend nahi karega.
