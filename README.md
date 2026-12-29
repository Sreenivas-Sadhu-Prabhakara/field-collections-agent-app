# Field Collections Agent App

Part of **[Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/)**: open-source tools for micro and small businesses in India and the Philippines. Catalog entry MSME-224.

A Flutter app for Android and iOS. The agent loads the day's assigned accounts. They record each cash, UPI or GCash collection with a geotag and a numbered receipt, or a visit with no payment. At the end of the day they reconcile against the assigned dues. Everything works offline and stays on the phone.

## What it does

- **Assigned accounts.** The office's list for a day is pasted in as CSV (`account_id,name,due`, plus optional `phone,address,lat,lng`). The whole list loads or none of it does. Bad amounts, a row with more values than the header (an unquoted `1,250`), repeated account ids (matched ignoring case, spaces and punctuation), broken coordinates and open quotes are each named by line. Look-alike names under different ids are flagged. Accounts can also be added one at a time.
- **Collections with a receipt.** Cash, UPI (India) or GCash (Philippines). A digital payment needs its reference, and the same reference cannot be recorded twice. Each payment gets a receipt number `R-<agent code>-<sequence>` straight away. The receipt freezes the due, what was already paid that day and what is still due, so later changes cannot rewrite it. The agent shares it from their own phone and marks it sent; the app shows "prepared" until then.
- **Visits with no payment.** "Not there (missed meeting)" or "met, did not pay", so an unpaid account shows as visited or as not visited.
- **Geotag.** A fresh fix is taken for every entry, never a last-known position. The entry stores the coordinates, accuracy, fix time and mock flag. It also names every doubt: no fix and why, a fix more than 2 minutes older than the entry, accuracy worse than 100 m, a mock location, or more than 300 m from the account's listed location. These thresholds are the app's own, not a regulation's.
- **Append-only register.** No edit and no delete. A wrong receipt is cancelled by a new entry that names it and gives a reason; the original stays, marked CANCELLED, and drops out of every total. Save time (the phone's clock) and any date the agent states, such as which day a cash handover is for, are separate fields.
- **Day close.** Rebuilt from the register every time, never from a stored running total. It shows:
  - each account's due against what it paid;
  - shortfalls and overpayments added up account by account;
  - payments from accounts not on the list, kept apart;
  - each payment mode;
  - cash collected against cash handed over;
  - UPI/GCash payments not yet found in the receiving statement;
  - doubtful locations, receipts not marked sent, and entries not yet in a handover file.

  It says "nothing open" only when all of these are clear, and adds that this covers only what is on this phone.
- **Handover file instead of sync.** A CSV of the day's entries (cancelled ones included and marked) and figures, shared or copied to the office. The app records that a file was produced, not that it arrived.
- **Lender mode.** Contact-hours guard, missed-meeting count, home/workplace warning, borrower-permission record and recovery-agent certificate. See the rules below. It is off for trade collections.

## Who it's for

Microfinance field officers, NBFC and lending-company collection agents, and distributor or wholesaler collection agents in India and the Philippines.

## The rules it implements

| Rule | What the app does | Source (checked) |
|---|---|---|
| RBI circular RBI/2022-23/108, *Outsourcing of Financial Services – Responsibilities of regulated entities employing Recovery Agents*, 12 Aug 2022: no calls to borrowers before 8:00 a.m. or after 7:00 p.m. for recovery | India lender mode: 08:00:00–19:00:00 allowed, fixed. Outside it a recovery visit is blocked and a payment needs the reason "customer came to pay". | https://www.rbi.org.in/Scripts/NotificationUser.aspx?Id=12378 (read 29 Dec 2026) |
| RBI (NBFC – Responsible Business Conduct) Third Amendment Directions, 2026, from 1 Jan 2027: same hours; a borrower may expressly allow other hours; microfinance at the agreed place, home or workplace only after 2+ missed meetings in a row; existing recovery agents to get the IIBF certificate within 1 year | A recorded borrower permission lifts the hours limit only for entries from 1 Jan 2027. The app counts missed meetings and freezes the count into each entry. It warns (does not block) on a home or workplace call with fewer than 2. The certificate number and date are stored and their absence is shown. | https://www.rbi.org.in/Scripts/NotificationUser.aspx?Id=13672&Mode=0 (from the catalog's law check of 22 Dec 2026) |
| RBI microfinance loan definition (household income up to ₹3,00,000; repayments up to 50% of monthly household income) | Not used: the app does not assess loans. | https://www.rbi.org.in/Scripts/NotificationUser.aspx?Id=13078&Mode=0 |
| SEC Memorandum Circular No. 18, s. 2019 (lending and financing companies and their third-party collectors): contact before 6 a.m. or after 10 p.m. is unfair, unless the account is more than 15 days past due or the borrower expressly consented | PH lender mode: default 06:00–22:00, **editable and shown as UNVERIFIED** until the agent ticks that they checked it. The two exceptions are offered as reasons. | ACCRA Law summary, https://accralaw.com/2019/10/08/stop-debt-collection-harassment/ (read 29 Dec 2026). The SEC text itself was not read. One search found no amendment, but 2025–2026 SEC issuances were not checked. |
| BSP-supervised lenders (banks, BSP-regulated microfinance) | **Not settled**: no BSP collection-hours rule was found. The editable PH window is the only control; check current rules. | — |
| Digital Personal Data Protection Act, 2023 and DPDP Rules, 2025 | Data never leaves the phone except in a file the agent shares (or a phone-to-phone transfer, see Scope). Android cloud backup is off. Settings words the duties as starting 13 May 2027 (a minimum of 1 year's retention of data and logs). There is no delete path in the register. | https://www.meity.gov.in/static/uploads/2025/11/53450e6e5dc0bfa85ebd78686cadad39.pdf (catalog law check, 22 Dec 2026) |
| TRAI Telecom Commercial Communications Customer Preference Regulations, 2018 | Not applicable as built: the app sends no SMS. Receipts are shared by the agent from their own phone. The customer's phone number is never used for anything else. | https://www.trai.gov.in/sites/default/files/2026-11/CR_10112026.pdf |
| BSP Circular 1238 (2026), zero fees for small merchants on e-payments received | Not implemented: the app records the amount the customer paid and does not track provider fees. | catalog law check, 22 Dec 2026 |

All rule figures live in one file, `lib/domain/rules.dart`, each with its source.

## Ways this tool could mislead its user, and what stops each

1. **"Fully collected" when an account is unpaid.** One customer's overpayment nets off another's shortfall, or an unvisited account simply has no line. *Shortfalls are summed per account; every listed account has a status, "not visited" included; open items list each.* Tests: `reconcile_test.dart`.
2. **A digital payment counted that never arrived, or counted twice.** *A reference is required and duplicates are refused across all live receipts. Every UPI/GCash payment stays "not yet found in the receiving statement" until marked.* Tests: `book_test.dart`.
3. **Cash short with no word.** *Cash collected (including off-list payments, excluding cancelled receipts) is set against cash handed over. "Not yet handed over" is shown instead of a zero gap.* Tests: `reconcile_test.dart`.
4. **A wrong amount, or a receipt changed afterwards.** *Strict amount parser: `1,5`, `80,50` and `1,00,00` are refused and quoted back. Indian and international grouping both work; a third decimal is refused, not rounded. The register is append-only with cancellations, receipts freeze their figures, and totals do not depend on replay order. A day's list cannot be replaced once entries are recorded against it. The country, and so the currency, cannot change under existing receipts.* Tests: `money_test.dart`, `book_test.dart`, `reconcile_test.dart`.
5. **A geotag that looks like proof but isn't.** *A fresh fix only. Missing, 0,0, stale, vague, mocked and far-from-account fixes are each named on screen, frozen into the entry and counted at day close.* Tests: `rules_test.dart`, `app_flow_test.dart`.
6. **"Synced", "sent" or "saved" when it wasn't.** *There is no sync, and the UI says so. A handover file is "produced", never "received"; a receipt is "prepared" until the agent marks it sent. A save the phone refused is reported as NOT recorded and not shown. Damaged storage opens a recovery screen, never an empty record. A screen opened before midnight cannot save into the next day.* Tests: `app_flow_test.dart`, `book_test.dart`.

## Install and run

Flutter 3.44 or newer.

```sh
flutter pub get
flutter run            # connected phone or emulator
flutter test
flutter analyze
flutter build apk --release
flutter build ios --release   # on a Mac with Xcode
```

Dependencies, each for something the app cannot do itself: `geolocator` (GPS), `shared_preferences` (on-phone storage), `share_plus` (the phone's share sheet).

## Scope and accuracy

- **No server, no sync, no backup.** The record is on one phone; the office gets the day only through the handover file. Uninstalling the app or losing the phone loses any day not yet handed over. Two phones must never use the same agent code, or receipt numbers will repeat.
- **Who can read the data:** this app, anyone who can unlock and use the phone, and whoever the agent shares a receipt or handover file with. Android cloud backup is switched off in the manifest, but on Android 12 and later a device-to-device transfer to a new phone can still copy the app's data; iOS device backups may include app data. Nothing is sent anywhere by the app; it has no internet permission.
- **The handover file is this app's own working layout** (`openmsme-field-collections-handover-v1`, defined only in `lib/domain/documents.dart`). It is not a format prescribed by RBI, BSP, SEC or any lender.
- It does not check payments with any bank or wallet, does not send SMS/WhatsApp/email, does not track the agent between entries, does not compute interest, penalties or loan eligibility, and does not make anyone compliant with any rule above.
- The contact-hours check uses the phone's own clock and time zone. A wrong phone clock gives a wrong check, and the receipt's time is the phone's time.
- The register is append-only inside the app, but it is not tamper-evident. Anyone with access to the phone's storage could alter the stored file, and the app has no hash chain to detect that.

MIT licensed.
