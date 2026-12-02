# VARDI visual system

## Direction

VARDI uses training-app references for legible metrics, compact information grouping and circular timer feedback. Its layout, branding and artwork are VARDI work. The Home hero combines muted, locally bundled track photography with a drawn track pattern. The Run screen uses a large distance reading and exposes horizontal accuracy, pace and elapsed time before the live route. Its route preview precedes the debrief and supports pinching, dragging and discrete zoom controls. The workout timer uses orange during work and teal during recovery, alongside explicit state text. GPS intervals use a compact countdown above distance and pace. Form illustrations move between two positions on demand and respect the device motion setting.

| Token | Dark | Light use |
| --- | --- | --- |
| Background | #101410 | #F9F8F1 |
| Secondary surface | #151B15 | #F5F4EC |
| Card | #1B221C | #F0F1E8 |
| Elevated | #263326 | #E5EBDC |
| Olive | #768C56 | Accent seed |
| Orange | #FF791F | Dark text on orange or darker orange on warm backgrounds |
| Primary text | #F2F4EF | #1B231C |
| Secondary text | #A5AFA4 | #4C5A4D |
| Success | #55C785 | #286845 |

Insets use 19 logical pixels. Panels use rounded corners, consistent gaps and visible separation. Buttons are 48 logical pixels or taller. The five destinations use icons with labels. Numbers use tabular figures in metrics and timers.

Manrope is bundled for Latin UI and Noto Sans Devanagari for Hindi and Marathi. Both are SIL OFL 1.1. System settings control text scaling and initial theme. The app respects reduced motion for tab changes. Route controls, question palettes and exercise controls expose semantic labels. All data visualisations are based on measured results.

The theme and shared components live in lib/core/ui.dart. Shell, app routing and dashboard live in lib/app. The photography retains the original VARDI track assets and credits. See [photo sources](PHOTO_CREDITS.txt).
