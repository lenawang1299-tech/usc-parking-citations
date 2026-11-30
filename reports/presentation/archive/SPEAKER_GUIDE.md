# Speaker guide: "Cloudy with a Chance of Citations"

About 10 minutes, 12 slides plus a "Who did what" slide for Q&A. Full scripts are in each slide's speaker notes.

## Suggested split (5 speakers, about 2 minutes each)

| Speaker | Slides | Part (course section) | Time |
|---|---|---|---|
| A | 1 to 3 | Title, audience poll, research question (Introduction) | ~2:00 |
| B | 4 to 5 | Data funnel and what "47%" means (Dataset) | ~2:00 |
| C | 6 to 8 | Forecast map, poll answer at Royal St., Downey Way (Preliminary results) | ~3:00 |
| D | 9 to 10 | Cheat sheet for all 11 lots, six methods (Results, Methods) | ~2:00 |
| E | 11 to 12 | Caveats, next steps, closing forecast (Discussion and next steps) | ~1:45 |

**Group of 4:** Speaker D also presents slides 11 and 12.

## The fun bits

- **Slide 2 is a live poll.** Ask for hands on 9am, 12pm or 3pm at Royal St. The answer (3pm) comes back on slide 7.
- **Weather metaphor throughout.** Icons follow one rule: clear under 10%, patchy 10 to 24%, cloudy 25 to 39%, storm 40% and up (share of class days with at least one ticket in that hour).

## Before presenting

- Fill in names and analysis roles on slide 13 (the course asks each group to state who did what).
- Say "enforcement was active", never "your chance of a ticket". All numbers are raw shares, before any model.

## Rebuild

From the repo root: `npm install pptxgenjs react-icons react react-dom sharp`, then `node reports/presentation/archive/build_deck.js`.
Every number on the slides is read from `outputs/preliminary/tables/share_lot_hour_daytype.csv` or the panel counts in `outputs/preliminary/EXPLANATION.md`; the three charts are the repo PNGs, unchanged.
