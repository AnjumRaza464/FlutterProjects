# AI Assistant — API Cost Flow (for client walkthrough)

Yeh diagrams GitHub par khud render ho jate hain. Cost ke numbers OpenAI ki
official pricing page (gpt-4o-mini, Dec 2026) se calculate kiye gaye hain.

## Diagram A — Ek query kaise cost banti hai

```mermaid
flowchart TD
    A[Farmer AI Assistant tool kholta hai] --> B{Login check}
    B -- Login nahi --> B1[Farmer Login / Register screen]
    B -- Logged in --> C{Sirf text hai ya photo bhi attach hai?}
    C -- Sirf text --> D[askCassia Cloud Function]
    C -- Photo attached --> E{Rolling 24-hour image<br/>quota check - Firestore}
    E -- Limit poori ho chuki --> E1["Blocked: Aaj ki image limit khatam,<br/>X ghante baad try karein"]
    E -- Quota available --> F[diagnoseCrop Cloud Function]
    D --> G[OpenAI gpt-4o-mini<br/>sirf text tokens]
    F --> H[OpenAI gpt-4o-mini<br/>image tokens + text tokens]
    G --> I[Cost = tokens x price per 1M]
    H --> I
    I --> J[Usage Firestore counter +<br/>OpenAI dashboard me log hota hai]
```

## Diagram B — Image quota enforcement (rolling 24 hours)

```mermaid
sequenceDiagram
    participant Farmer
    participant App as Cassia Grower App
    participant FN as Cloud Function
    participant Quota as Firestore (rolling 24h counter)
    participant AI as OpenAI gpt-4o-mini

    Farmer->>App: AI Assistant kholta hai, N photo attach karta hai
    App->>FN: diagnoseCrop(photos, crop, stage, notes)
    FN->>Quota: Pichle 24 ghanto me kitni images use hui, check karo
    alt Quota available (4 me se kam use hui)
        Quota-->>FN: OK, remaining = 4 - used
        FN->>AI: photos + prompt bhejo
        AI-->>FN: diagnosis wapas aata hai (image + text tokens bill hote hain)
        FN->>Quota: used counter +N update karo
        FN-->>App: diagnosis result dikhao
    else Quota khatam (4 poori ho chuki, 24h abhi nahi guzre)
        Quota-->>FN: limit reached
        FN-->>App: "Aaj ki limit poori ho gayi" error dikhao
    end
```

## Cost table — per query

OpenAI gpt-4o-mini official rate: $0.15 / 1M input tokens, $0.60 / 1M output
tokens (Dec 2026). 1 USD ≈ 280 PKR (approx, **live rate check karein bhejne
se pehle** — yeh fluctuate karta hai).

| Query type | Per-query cost (USD) | Per-query cost (PKR, approx) |
|---|---|---|
| Crop diagnose — 1 photo | ~$0.004 | ~Rs. 1.1 |
| Crop diagnose — 2 photos | ~$0.008 | ~Rs. 2.2 |
| Crop diagnose — 3 photos | ~$0.012 | ~Rs. 3.4 |
| Crop diagnose — 4 photos (1 diagnose call) | ~$0.016 | ~Rs. 4.5 |
| Ask Cassia — 1 text message | ~$0.0004 | ~Rs. 0.11 |

## Monthly cost ceiling — 50 users, worst-case (sab farmers roz apni 4-image limit poori use karein)

| | Monthly (USD) | Monthly (PKR, approx) |
|---|---|---|
| Crop diagnose images (4/din/user, rolling 24h) | ~$24 – $26 | ~Rs. 6,700 – 7,300 |
| Ask Cassia text chat (estimate) | ~$3 – $5 | ~Rs. 840 – 1,400 |
| **Total worst-case ceiling** | **~$27 – $31** | **~Rs. 7,500 – 8,700** |

**Note:** Yeh *worst-case ceiling* hai — matlab agar literally har farmer roz
apni poori 4-image limit use kare. Real-world mein zyada tar farmers roz crop
diagnose nahi karenge (disease season mein spike hoga, warna kam), to asal
monthly bill is se kaafi kam rahega. 4/din ek safety-cap hai (abuse se
bachne ke liye), na ke expected average usage.
