# PotIQ Store and Legal Drafts — For Owner Review Only

Status: working copy; not approved for publication, not legal advice, and not a statement that external configuration is complete. Bracketed fields must be completed by the owner. No company/legal identity, support address, store product ID, or legal approval is assumed here.

## Store listing draft

### App name

PotIQ

### Short description

Score snooker with friends, track your matches, and follow your progress.

### Long description

PotIQ is a mobile snooker scoring and match-history app built for players and scorers.

- Score Standard Snooker Singles and Doubles Snooker V1/V2.
- Play separate Century, Team Century, Shootout, and Points Mode formats.
- Use local scoring and keep match records available on the device.
- Create shared live matches with participant roles and scorer permissions when the service is configured and Premium access is verified.
- Review mode-specific match history and event-derived statistics.
- Manage your profile, visibility preferences, and subscription access.

Some features require an internet connection, a PotIQ account, or verified Premium access. Store availability, subscription offers, and trial eligibility are determined by the applicable Apple or Google store. Match synchronization and live services depend on PotIQ backend availability. [Owner: confirm final feature list and regional availability before submission.]

### Store metadata still required

- App subtitle / promotional text and localized translations.
- Search keywords, category, age rating, privacy/data-safety questionnaires, and review notes.
- Screenshots and preview material for supported device sizes.
- Final support URL, privacy-policy URL, and terms URL on the approved HTTPS domain.
- Subscription display names, localized pricing, offer descriptions, product IDs, and review screenshots from the configured stores.
- Final release notes and verified support contact.

## Privacy policy draft

**PotIQ Privacy Notice — draft for legal and owner review**  
Effective date: [date]  
Data controller / operator: [legal entity name and registered address]  
Contact: [approved privacy contact email or web form]  
Public URL: [HTTPS privacy-policy URL]

### Information PotIQ handles

PotIQ can handle account identifiers and credentials through its authentication provider; profile details such as display name and username; match participants, scores, scoring events, and match settings; friend relationships and visibility/block preferences; and subscription status needed to enforce access. Match records may be stored on the device and, for supported account-backed features, in PotIQ's Supabase service. Personal match archives and verified competitive results are separate record types.

Payment card details are handled by Apple or Google. PotIQ's RevenueCat integration is intended to receive store product and transaction status for entitlement verification; PotIQ should not describe itself as receiving full card numbers. Exact provider roles, data fields, hosting regions, and transfer locations require confirmation from the configured provider accounts and legal review.

### How information is used

Information is used to authenticate accounts, show profiles and match history, save and synchronize supported match records, provide the selected game features, enforce privacy and Premium access, process support requests, and protect the service. Public rankings are not enabled by this draft. Local/manual records are personal history and are not by themselves verified competitive results.

### Sharing and providers

The release configuration is expected to use Supabase for authentication/database/realtime services, Apple App Store or Google Play for billing, and RevenueCat for subscription status and store transaction coordination. [Owner/legal reviewer: confirm providers, subprocessors, processing regions, analytics/crash-reporting tools, and any other SDKs before publication.]

PotIQ must not make match information public contrary to a player's visibility choices. Public/friends sharing behavior must be confirmed against the production policy and backend settings before this notice is published.

### Retention and deletion

The app supports local removal of account-scoped records from the current device. Server-side account deletion and anonymization are not enabled for irreversible processing until the owner approves the retention/anonymization policy. This draft does not promise a specific deletion deadline or retention period. [Owner/legal reviewer: decide treatment of match history, event audit records, safety/security records, billing records, backups, and legal retention obligations; then fill in retention periods and deletion process.]

### Security, children, international transfers, and rights

PotIQ intends to use access controls and server-side authorization to protect account and match data. This draft does not claim a particular certification or guarantee. [Legal reviewer: specify applicable privacy rights, request process, age eligibility/children's policy, international transfer safeguards, complaint authority, and security incident contact based on the operating entity and launch regions.]

### Changes and contact

Material changes will be described at [approved notice location]. Privacy questions can be sent to [approved privacy contact].

## Terms draft

**PotIQ Terms of Use — draft for legal and owner review**  
Effective date: [date]  
Contracting entity and jurisdiction: [legal entity, address, governing law, and venue]  
Support contact: [approved contact]  
Public URL: [HTTPS terms URL]

### Service and accounts

PotIQ provides mobile snooker scoring, match history, and related features. Some records are stored locally; supported connected features may synchronize through PotIQ's services. Users are responsible for keeping account credentials secure and providing accurate account details.

### Game records and competitive results

Local scoring and manually entered results are provided for personal use unless a result is explicitly accepted by PotIQ's verified competitive-results service. A local record does not guarantee a public rating or ranking. Users must not manipulate, falsify, or disrupt match records or other users' access.

### Premium subscriptions

Potential plans include weekly, monthly, and annual subscriptions offered through the applicable Apple or Google store. The store displays the applicable price, renewal terms, and any available trial before purchase. A 14-day trial is shown only when the store confirms eligibility for that exact offer. Billing, renewal, cancellation, refunds, and purchase restoration are subject to the applicable store terms and configured offer.

### Acceptable use, availability, and changes

Users may not misuse the service, bypass access restrictions, or interfere with other players. Connected features depend on network and backend availability. [Owner/legal reviewer: approve suspension, service-change, warranty, liability, dispute, and termination terms; no wording is supplied here because governing law and company details must be confirmed.]

### Contact and updates

Support: [approved support email or web form]  
Terms updates: [approved notice location and process]

## Support material draft

### Support page content

**PotIQ Support**

For help with sign-in, match history, scoring corrections, subscriptions, privacy requests, or account access, contact [approved support email/web form]. Include the app version, device model, operating-system version, and a description of the issue. Do not send passwords, store receipts containing unnecessary personal information, or authentication codes.

Privacy requests: [approved privacy contact/process].  
Subscription billing and cancellation: use the subscription settings for the Apple Account or Google Account that made the purchase.  
Service status: [approved status/support URL].

### Owner review before publication

- Confirm legal entity, jurisdiction, privacy controller, and official support/privacy contacts.
- Confirm all providers, data categories, hosting locations, retention periods, and international transfer language.
- Decide and approve retention/anonymization before enabling server-side account deletion.
- Confirm store plan terms, trial eligibility, renewal/cancellation disclosures, and actual product IDs.
- Have qualified counsel review the privacy notice and terms for every launch jurisdiction.
- Publish only after the HTTPS URLs, app behavior, provider setup, and store disclosures agree.
