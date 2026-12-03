# Speed coach: race comparison data

The Speed coach can say where a time sits among race finishers ("faster than 84% of 10K finishers"). The app holds only
small summary tables, typed into `Shared/Coach/Engine/Speed/FinisherPercentiles.swift`. No race result, name or raw
dataset is in the app or this repository.

## Sources

| Used for | Source | Link |
| --- | --- | --- |
| Percentile tables for 5K, 10K, half and marathon, for everyone, women and men (fastest 1%, then 10% to 90%) | RunRepeat, Compare Running Finish Times: 35 million results from 28,000 races, updated March 2024 | https://runrepeat.com/how-do-you-masure-up-the-runners-percentile-calculator |
| Age shift for 5K and 10K: median 5K time by age band and sex, over the sex's whole median | Brian Rock, What's a Good 5K Time? (Outside, 2025): 2.2 million US 5K results from 2024 | https://run.outsideonline.com/road/road-racing/whats-a-good-5k-time-heres-what-the-latest-data-says/ |
| Age shift for the half and marathon: average marathon time by age band, over the overall average | RunRepeat, The State of US Marathons 2025: 10.5 million US results | https://runrepeat.com/the-state-of-us-marathons-2025 |

## Where they're credited

- In the app, the info button beside the comparison opens `FinisherSourcesView` ("About These Numbers").
- Settings › FAQ › The Coach › "How does the coach compare my time with other runners?", with links.
- Terms and Conditions › Race Comparisons (`TERMS.md` and `LegalDocument.swift`).

`SpeedPercentileTests` fails if a source is missing from the FAQ or the terms stop naming the sources.

## Before shipping

Ask RunRepeat and Brian Rock for permission to use the figures this way. Wind Run isn't affiliated with either.

## How the numbers are used

1. Pick the table for the distance (and sex, if the runner set one in the card).
2. With an age, divide the time by the age factor for that age, read along straight lines between band middles.
3. Read the share of the field at or faster than that time along the table, drawn out past its ends, and show
   100 minus it, kept between 1 and 99.5.

Age, birthday and sex stay on the device. They're never synced, exported or logged.
