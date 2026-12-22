# Phase 2.13 — Wave_2 Tester Consent & Onboarding

**Planning artifact. No tester is enrolled by this document.** Consent must be obtained per tester
before any owner-approved activation.

## Consent message (English)
> **MakanMana Beta — Algorithm 2 (controlled test)**
> Thank you for helping test MakanMana. Please read before joining:
> - You are testing **beta software**. The recommendation engine (Algorithm 2) is under a
>   **controlled beta** and its suggestions **may differ** from the public version.
> - Always **verify opening hours, halal status and allergy suitability yourself** before eating.
>   **MakanMana does not provide medical or allergy certification.**
> - When giving feedback, **please do not include private medical details.**
> - Your in-app **usage events may be analysed in masked or aggregate form** to improve the app.
> - You use **your own account**, and you can **leave the beta at any time**.
> - **Beta access may expire automatically.**
> - Taking part **does not guarantee free paid-plan access** beyond the test period.
>
> Reply **"I AGREE"** to join, or ignore this message to decline.

## Consent message (Bahasa Melayu)
> **Beta MakanMana — Algorithm 2 (ujian terkawal)**
> Terima kasih kerana membantu menguji MakanMana. Sila baca sebelum menyertai:
> - Anda menguji **perisian beta**. Enjin cadangan (Algorithm 2) dalam **beta terkawal** dan
>   cadangannya **mungkin berbeza** daripada versi awam.
> - Sentiasa **sahkan waktu buka, status halal dan kesesuaian alahan sendiri** sebelum makan.
>   **MakanMana tidak memberi pengesahan perubatan atau alahan.**
> - Semasa memberi maklum balas, **jangan sertakan butiran perubatan peribadi.**
> - Peristiwa penggunaan anda **mungkin dianalisis dalam bentuk bertopeng atau agregat.**
> - Anda guna **akaun sendiri**, dan boleh **keluar dari beta pada bila-bila masa.**
> - **Akses beta mungkin tamat secara automatik.**
> - Penyertaan **tidak menjamin akses pelan berbayar percuma** selepas tempoh ujian.
>
> Balas **"SAYA SETUJU"** untuk menyertai, atau abaikan untuk menolak.

## Consent record (per tester — no unnecessary identity data)
| Field | Notes |
|---|---|
| tester_label | e.g. WAVE2_T1 (no real name required in report) |
| consent_status | PENDING / AGREED / DECLINED / WITHDRAWN |
| consent_timestamp | server timestamp when AGREED |
| approved_account | masked UID **only after account exists** |
| beta_duration | activation → proposed expiry |
| withdrawal_status | ACTIVE / WITHDRAWN + timestamp |

**Do not collect:** full email, OAuth data, exact GPS, raw health/allergy profile, payment info,
national ID, or any identity beyond what is strictly needed to grant beta to their own account.

## Withdrawal
A tester may withdraw any time by message. On withdrawal: mark `withdrawal_status=WITHDRAWN`,
and their beta membership is removed via a separately approved action (not automatic in this plan).
Withdrawal must be **frictionless and honoured promptly**.
