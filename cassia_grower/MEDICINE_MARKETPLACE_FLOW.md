# Medicine Marketplace — Business Flow (for client walkthrough)

Yeh diagrams GitHub par khud render ho jate hain. Open decisions
`MEDICINE_MARKETPLACE_QUESTIONS.md` me hain.

## Diagram A — Seller onboarding & listing

```mermaid
flowchart TD
    A[Medicine Seller applies in app<br/>shop details + phone] --> B{Admin reviews<br/>application}
    B -- Reject --> C[Seller notified: rejected]
    B -- Approve --> D[medicine_seller_directory entry created<br/>status: approved]
    D --> E[Seller adds a medicine listing<br/>name, crop, product-type tags, pack, photo]
    E --> F{Admin reviews listing}
    F -- Reject --> G[Listing stays hidden]
    F -- Approve --> H[Medicine goes live in catalog<br/>medicines/available = true]
```

## Diagram B — Diagnosis → purchase → commission

```mermaid
sequenceDiagram
    participant Farmer
    participant App as Cassia Grower App
    participant AI as diagnoseCrop (Cloud Function)
    participant DB as Firestore (medicines)
    participant Seller as Medicine Seller
    participant Admin as Cassia Admin Panel

    Farmer->>App: Takes photo, taps "Diagnose My Crop"
    App->>AI: photos + crop/stage/notes
    AI-->>App: diagnosis + productTags (e.g. fungicide-copper-based)
    App->>DB: query medicines where tags match + crop matches
    DB-->>App: matching medicine listings (with seller info)
    App-->>Farmer: Diagnosis cards + "💊 Recommended medicines"
    Farmer->>App: Adds medicine to cart, sends order
    App->>DB: save medicine_order (sellerUid, items, status=new)
    App-->>Seller: WhatsApp message with order details
    Seller-->>Farmer: Confirms price & delivers (outside app)
    Admin->>DB: marks order "delivered", enters final sale amount
    DB->>DB: commissionAmount = finalAmount × commissionPercent
    DB-->>Seller: commissionOwed balance increases
    Seller->>Admin: Pays commission periodically (bank/cash)
    Admin->>DB: marks commission "settled" (commissionOwed -= amount)
```

## Diagram C — Data overview (what connects to what)

```mermaid
flowchart LR
    subgraph Farmer App
        CD[Crop Doctor screen]
        MS[Medicine Shop screen]
        CART[Medicine cart / order]
    end
    subgraph Backend
        FN[diagnoseCrop Cloud Function]
        FS[(Firestore)]
    end
    subgraph Admin Panel
        SELL[Medicine Sellers screen]
        CAT[Medicine catalog screen]
        ORD[Medicine Orders / Commission screen]
    end

    CD -->|photos| FN -->|diagnosis + productTags| CD
    CD -->|tags + crop| FS
    FS -->|matches| MS
    MS --> CART --> FS
    FS -. orders .-> ORD
    SELL --> FS
    CAT --> FS
    ORD -->|commission ledger update| FS
```
