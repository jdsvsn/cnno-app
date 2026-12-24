# LOGAI: AI-assisted work log

Course rule: significant AI-assisted work is recorded here and linked to the feature and the GitHub pull request or commit.

| Date | Tool | Feature / FR | What AI produced | Human review | PR / commit |
|---|---|---|---|---|---|
| 2026-11-18 | Claude Code (Claude Opus 5.5) | FR-01 to FR-14, FR-AI-01, FR-AI-02 (early version for M2) | Flutter project structure, models, Provider state, Firebase services, all 9 screens from the Figma mockup, Firestore and Storage rules, Cloud Functions (Gemini recommendation and assistant, email receipt), unit tests for business rules | Jude: reviewed against CLAUDE.md, SRS and Figma; ran `flutter analyze` and `flutter test` | Initial app commit |
| 2026-11-20 | Claude Code (Claude Opus 5.5) | FR-05, FR-07, FR-08, FR-09, FR-AI-01, FR-AI-03; team workflow | Unit tests for order model, formatting, cart and AI fallback; GitHub Actions test workflow; AppConfig message refactor; README workflow section | Jude: reviewed each change; ran `flutter analyze` and `flutter test` (46 tests pass) | #20, #21, #22, #23, #24, #25, #26 |
| 2026-12-24 | Claude Code (Claude Opus 5.5) | FR-10, FR-11, FR-15, FR-AI-01 to FR-AI-04; release | Move to the free Spark plan: Gemini via Firebase AI Logic, assistant retry and feedback, EmailJS receipt with resend, admin photos in Firestore, local order status notifications, Firestore rules for aiUsage and aiFeedback, release signing, 17 new unit tests, docs | Jude: chose the free-tier design; reviewed; ran `flutter analyze` and `flutter test` (62 tests pass) | branch `free-tier-spark` |

## Notes on AI design (FR-AI-01, FR-AI-02)

- Gemini is called through Firebase AI Logic (Gemini Developer API, free tier). Firebase holds the key; it is not in the app or the repository. (Until 2026-12-24 this used Cloud Functions, which need the paid Blaze plan.)
- Product, price and availability answers come from the Firestore `products` collection, sent to the model on every request. The prompt forbids inventing prices or promises (BR-09).
- If the model is not confident, the assistant answers: "I am not sure about that one. Please contact CNNO directly and they will help you." If it fails or times out, it shows an error with a **Try again** button (FR-AI-03).
- Customers can rate any AI answer or recommendation with thumbs up or down (FR-AI-04). Ratings go to the `aiFeedback` collection, readable only by the admin.
- Only flavour preferences and product names are sent for recommendations. No names, emails or phone numbers (PDPA 2010).
- Daily limit of 50 AI calls per user (`aiUsage` collection, enforced by Firestore rules so a user can only count up by one).
