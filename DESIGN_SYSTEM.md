# PotIQ Design System

Status: direction and tokens for review. No visual components are implemented in this phase.

PotIQ should feel like a premium sports product: dark, quiet, precise, and fast to read under club lighting. The player application and the club dashboard share tokens and differ in layout. Club branding tints specific moments. It does not replace the product chrome.

## 1. Principles

- Dark black backgrounds and charcoal surfaces.
- Emerald as the PotIQ accent.
- Premium minimalism. One primary action per view.
- Clear hierarchy: status and score first, controls second, history third.
- Typography that stays legible on a phone at the table and on a television.
- Motion that explains a change of state. No decorative animation on scoring controls.
- Accessible contrast, including when a club colour is applied.
- The same component behaves the same way everywhere it appears.

## 2. Two product expressions

### Player application

Designed for one-handed and two-handed phone use, often beside a table.

- Large scoring targets.
- The current break, score, and whose turn is visible without scrolling.
- Navigation is a small set of destinations: Play, Clubs, Rankings, Profile.
- Discovery and profiles can be more spacious than the scorer.

### Club dashboard

Designed for repeated operational work on a laptop or tablet.

- Dense, calm tables and status boards.
- The dashboard answers: tables free or busy, open bills, live matches, items needing a decision.
- Forms for tables, prices, and staff use clear labels and immediate validation.
- Destructive actions (void match, adjust bill, remove staff) require an explicit confirmation and produce an audit entry.

### Public scoreboard

- Readable from across a room.
- Score, players, frame or rack, and clock. Secondary detail is available on a phone view of the same match.
- Spectator pages do not show phone numbers, emails, billing, or private notes.

### Platform administration

- Uses the same tokens and components as the club dashboard.
- Visual density favours search, status, and audit history.
- It is a separate application so its navigation cannot be confused with club operations.

## 3. Colour tokens

Values are proposals for the first implementation. They are not yet coded as Flutter or CSS variables.

| Token | Hex | Use |
| --- | --- | --- |
| `bg.canvas` | `#070808` | Application background |
| `bg.surface` | `#121614` | Cards, sheets, side navigation |
| `bg.surface-raised` | `#1B211E` | Popovers, selected rows, input fills |
| `bg.inverse` | `#F3F6F4` | Rare light chips on dark UI |
| `border.subtle` | `#2A332E` | Dividers and card edges |
| `text.primary` | `#F4F7F5` | Primary text |
| `text.secondary` | `#A7B2AC` | Supporting text |
| `text.disabled` | `#6E7873` | Disabled labels |
| `accent.emerald` | `#1FA971` | Primary actions, focus, live state |
| `accent.emerald-strong` | `#167A52` | Pressed primary actions |
| `accent.emerald-soft` | `#14352A` | Selected navigation, soft highlights |
| `status.live` | `#1FA971` | Live match or occupied-in-play |
| `status.warning` | `#E0A100` | Clock running low, pending approval |
| `status.danger` | `#E15A4A` | Fouls, errors, destructive actions |
| `status.info` | `#7BA3C9` | Neutral information |
| `score.player-a` | `#F4F7F5` | Score numerals |
| `score.player-b` | `#F4F7F5` | Score numerals |
| `table.free` | `#1FA971` | Available table |
| `table.occupied` | `#E0A100` | Session in progress |
| `table.unavailable` | `#6E7873` | Closed table |

Contrast intent:

- `text.primary` on `bg.canvas` and `bg.surface` exceeds WCAG AAA for normal text.
- `text.secondary` on `bg.surface` is specified to meet WCAG AA. Verify the pair when the font is chosen.
- `accent.emerald` is a fill for buttons with `bg.canvas` or near-black label text, not a colour for small grey-on-green text.
- Club primary and secondary colours are checked before use as text. If a club colour fails AA against the surface behind it, the product uses the club colour as a border or a small brand mark and keeps PotIQ text colours for information.

Do not use pure `#000000` and `#FFFFFF` as the only pair. The charcoal scale keeps the interface from looking like an unstyled terminal while remaining dark.

## 4. Club branding application

Club branding may appear on:

- Club profile headers.
- Table cards inside that club.
- Match scoreboards for matches played at that club.
- Tournament pages owned by that club.
- The club dashboard sidebar mark.

Club branding does not recolour:

- Destructive actions.
- Form errors.
- The platform administration application.
- Another club's data.

Each club stores `primary_colour` and `secondary_colour` as hex strings validated to `#RRGGBB`. Logos are images in Storage, with a maximum size set when uploads are implemented.

## 5. Typography

**Proposed and not yet licensed or bundled.**

| Role | Proposed family | Use |
| --- | --- | --- |
| UI | Source Sans 3 | Body, forms, navigation |
| Score | Barlow Condensed | Scores, timers, table numbers |

Both families are widely available open fonts. A commercial brand font can replace them later through the token names, without renaming components.

| Token | Size / line height | Weight | Use |
| --- | --- | --- | --- |
| `display.score` | 64 / 64 | 600 | Phone scoreboard |
| `display.score-tv` | 120 / 120 | 600 | Television scoreboard |
| `title.1` | 32 / 40 | 600 | Screen title |
| `title.2` | 24 / 32 | 600 | Section title |
| `title.3` | 18 / 24 | 600 | Card title |
| `body` | 16 / 24 | 400 | Default reading text |
| `body.strong` | 16 / 24 | 600 | Emphasis |
| `label` | 14 / 20 | 600 | Buttons, inputs, table headers |
| `caption` | 13 / 18 | 400 | Metadata |

Use tabular figures for scores, money, and clocks so digits do not shift as values change.

## 6. Spacing, radius, and elevation

4-point scale: 4, 8, 12, 16, 24, 32, 48, 64.

| Token | Value | Use |
| --- | --- | --- |
| `radius.sm` | 8 | Inputs, chips |
| `radius.md` | 12 | Cards |
| `radius.lg` | 16 | Sheets and dialogs |
| `radius.pill` | 999 | Status pills |

Elevation is expressed with a lighter surface, not with a heavy shadow. Shadows stay subtle because the base background is nearly black.

| Token | Value |
| --- | --- |
| `shadow.overlay` | `0 16px 48px rgba(0, 0, 0, 0.45)` |

## 7. Layout

| Viewport | Club dashboard | Player app | Public board |
| --- | --- | --- | --- |
| Phone | Supported for checking status, not for complex setup | Primary | Spectator follow |
| Tablet | Primary operational layout | Supported | Spectator follow |
| Desktop | Primary operational layout | Not a target | Discovery and TV |
| Television | Not a target | Not a target | Large scoreboard |

Dashboard content width caps at 1280 px with a fixed side navigation on desktop. Tables scroll inside their region so filters stay put.

Player scoring screens keep the primary action inside the thumb zone. The bottom of the phone is reserved for the next scoring action, not for decorative branding.

## 8. Component inventory

Build these as shared components when implementation starts. Do not generate the full screen set during the architecture phase.

| Component | Notes |
| --- | --- |
| Button | Primary, secondary, quiet, danger. One primary per view. |
| Icon button | Minimum 44 × 44 pt target on mobile. |
| Text field | Label always visible. Error text under the field. |
| Select | Same label and error pattern as text fields. |
| Status pill | Live, free, occupied, unavailable, pending, ended. |
| Card | Surface, optional club accent border. |
| Data table | Sortable header, row actions, empty state. |
| Scoreboard | Players, scores, break or balls remaining, turn, clock. |
| Shot clock | Remaining seconds, warning state, timeout state. |
| Table tile | Name, discipline, rate, availability. |
| Money | Minor units formatted with the currency code. |
| Dialog | Confirm destructive actions by naming the object. |
| Toast | Short result of an action. |
| Empty state | What is missing and the next action. |
| Permission gate | Hides an action the person cannot perform, while the server still refuses the request. |

## 9. Scoring UI behaviour

- The engine result is what the screen displays after the server accepts an action.
- A control that the current rules snapshot rejects is disabled, with a short reason.
- Foul and timeout actions use the danger colour and name the points or penalty.
- After a dropped connection, the board shows that it is resyncing and then replaces local optimism with the server state.
- Spectator mode renders the scoreboard without scoring controls.

## 10. Motion

| Interaction | Duration | Notes |
| --- | --- | --- |
| Button press | 80 ms | Opacity or surface change |
| Sheet | 200 ms | Standard ease |
| Score change | 120 ms | Numeral update, no bounce |
| Live indicator | 1.6 s pulse | Opacity only, and only on the live pill |

Respect the operating system reduced-motion setting. When reduced motion is on, pulses and sheets appear without travel.

## 11. Content

- Name the club, table, player, and match in confirmations.
- Use "frame" for snooker and "rack" for pool.
- Use "session" for billed table time and "match" for scored play. The two can happen together and are not the same word.
- Format money with the currency code (`AED 48.00`) until a locale decision is made.
- Format match clocks as `m:ss` under one hour and `h:mm:ss` at one hour or more.
- Empty club lists explain that no club matched the search and offer a way to clear it.

## 12. Implementation notes

When the design system is coded:

- Flutter tokens live in `cueiq_mobile/lib/core/theme/`.
- Web tokens live in one shared stylesheet or package consumed by the club dashboard, public web, and platform admin.
- Token names stay the same across Dart and CSS.
- Club colours are runtime values. PotIQ colours are build-time tokens.
- Components do not read a match, a price, or a permission directly. Callers pass data in.

No screens, fonts, or component libraries are added in the documentation phase.
