//
//  FAQ.swift
//  Wind Run
//
//  The questions and answers shown under Settings > FAQ, grouped by topic, laid out like PowerJack's.
//  Keep the answers in step with the app: a change to how a feature works should change its answer too.
//

import Foundation

struct FAQ {
    struct Topic: Hashable {
        let title: String
        let entries: [Entry]
    }

    struct Entry: Hashable {
        let question: String
        let answer: [Part]
        var sources: [Source] = []
    }

    /// A paragraph of an answer, or one of its diagrams. Paragraphs can be written as plain strings.
    enum Part: Hashable, ExpressibleByStringLiteral {
        case text(String)
        case figure(Figure)
        /// A screenshot from the app with the control the answer talks about circled.
        case image(Screenshot)

        init(stringLiteral text: String) {
            self = .text(text)
        }
    }

    /// The diagrams that explain how the coach plans, drawn by `FAQFigure`.
    enum Figure: Hashable, CaseIterable {
        case growthRate, easyBase, completion
        case weeklyLoop
        case buildUp
        case weekSplit
        case injury
    }

    /// A screenshot in the asset catalog's FAQ folder, and a line saying what's circled in it.
    struct Screenshot: Hashable {
        let name: String
        let caption: String

        /// The image's name in the asset catalog.
        var assetName: String { "FAQ/" + name }
    }

    struct Source: Hashable {
        let title: String
        let url: URL
    }
}

extension FAQ {
    /// Every question, in the order the page shows them.
    static var entries: [Entry] { topics.flatMap(\.entries) }

    /// The entries for these questions, in the order given.
    static func entries(for questions: [String]) -> [Entry] {
        let byQuestion = Dictionary(entries.map { ($0.question, $0) }, uniquingKeysWith: { first, _ in first })
        return questions.compactMap { byQuestion[$0] }
    }

    /// Every topic, in the order the page shows them: the big picture first, then screen by screen.
    static let topics: [Topic] = coreTopics + controlTopics

    static let coreTopics: [Topic] = [
        Topic(title: "About Wind Run", entries: [
            Entry(
                question: "What is Wind Run?",
                answer: [
                    "A quiet running app for iPhone and Apple Watch. Start a run and see where you went, follow a workout you built, or let the coach build your weekly distance up to an event.",
                    "Rides and hikes work too, with their own displays and call-outs.",
                ]
            ),
            Entry(
                question: "Why was Wind Run made?",
                answer: [
                    "Many running apps are busy with feeds, badges and accounts. Wind Run is for runners who want a clean, simple app that gets out of the way and lets them get to work.",
                    "It's mostly made for training for anything from a 5K to a marathon: a coach that builds your distance safely, workouts with warm-ups and intervals, and a plain run when you just want to go.",
                    "It's also private by design: no account, no ads and no tracking. And its code is public, so anyone can see exactly how it works.",
                ]
            ),
            Entry(
                question: "Who is Wind Run for?",
                answer: [
                    "Adults who run, whether you're working toward your first 5K or your next marathon.",
                    "The coach's plans are general. They're built from what you tell the app and from your runs, and the coach doesn't know your health. If you have an injury or a medical condition, check with a doctor before you start a plan.",
                ]
            ),
            Entry(
                question: "Is my running private?",
                answer: [
                    "Yes. There's no account to make, and no ads, analytics or tracking. Your runs, routes and heart rate stay on your iPhone and Apple Watch. There's no Wind Run server to send them to.",
                    "They only leave your devices if you turn on iCloud Sync or Save workouts to Health, or share an export yourself. Settings › Legal › Privacy Policy has the whole story.",
                ]
            ),
        ]),
        Topic(title: "Running with Wind Run", entries: [
            Entry(
                question: "How do I start a run?",
                answer: [
                    "Open the Run tab and tap Start Run. That's it: no setup, no goal.",
                    "With a coach plan running, today's run sits in a row under it: tap it to open the workout and start. The Workout tab has more ways to start: a Distance Run, a Timed Run, a Free Run, a ride, a hike, or one of your own workouts.",
                    "Tap Finish when you're done. Wind Run asks first, so a bump in your pocket can't end your run. A run that looks started by mistake, such as a few seconds long, can be thrown away instead of saved.",
                ]
            ),
            Entry(
                question: "Can I build my own workout?",
                answer: [
                    "Yes. On the Workout tab, tap New Workout. Every workout has three parts: an optional warm-up, the main workout, and an optional cooldown.",
                    "The main workout can be a time, a distance, a free run or intervals. A distance can be a race distance, like a 5K or a half marathon, to the meter. Add a target pace if you want one.",
                    "Each interval step ends after a time, after a distance, at a waypoint, or when you tap Next on the run screen, the Lock Screen or your watch. So \"10 min warm-up, 5 × (3 min hard, 2 min easy), 10 min cooldown\" takes a few taps.",
                    "Swipe a workout to edit or delete it.",
                    shot("workouts-new", "New Workout, on the Workout tab."),
                ]
            ),
            Entry(
                question: "What's a waypoint?",
                answer: [
                    "A spot you pick on a map. A step that ends at a waypoint ends when you run past it, so you can run hard to the end of the park and jog back, wherever that is.",
                    "Wind Run watches for you crossing it, whichever way you come in.",
                ]
            ),
            Entry(
                question: "Can I change what the run screen shows?",
                answer: [
                    "Yes. A display is two big numbers and four smaller ones, and it's what your iPhone, Apple Watch and Lock Screen show during a workout.",
                    "Open the Workout tab's ••• menu and tap Displays to make your own, edit one, or pick your default. There are nearly 30 things to show, like pace, heart rate, splits, climb, grade and time of day.",
                    "Each workout can have its own display too. Pick it when you edit the workout. Rides and hikes start with displays made for them.",
                    shot("workouts-more", "Displays, in the Workout tab's ••• menu."),
                ]
            ),
            Entry(
                question: "How do voice call-outs work?",
                answer: [
                    "Turn them on in Settings › Personalization › Voice Call-outs. Pick a split, every distance from ¼ mi to 5 mi (or 250 m to 5 km) or every stretch of time from 30 sec to 30 min, and what you'd like to hear.",
                    "You can hear the pace of the split you just ran, your last mile or kilometer, your average, and your pace right now. Rides call out speed instead. Running and cycling keep their own choices.",
                    "The voice is recorded into the app, so it works with no signal and nothing is sent anywhere. The speaker button on the run screen mutes it for that run.",
                    shot("settings-callouts", "Voice Call-outs, in Personalization."),
                ]
            ),
            Entry(
                question: "Can my watch or iPhone buzz?",
                answer: [
                    "Yes. In Settings › Personalization › Haptics, pick which devices buzz and how strongly. They buzz when a step changes, a goal is reached, an open step has gone on a while, or auto-pause stops or starts the clock.",
                    "Each device buzzes during the runs it records, so a run on your iPhone doesn't buzz your watch.",
                    shot("settings-haptics", "Haptics, in Personalization."),
                ]
            ),
            Entry(
                question: "What does auto-pause do?",
                answer: [
                    "It stops the clock when you stop, such as at a crossing, and starts it again when you move. Turn it on in Settings › Health & Motion.",
                    "With Motion & Fitness allowed, it waits for your footsteps and GPS to agree that you've stopped, so GPS drift can't keep the clock going, and only your footsteps start it again.",
                    shot("settings-auto-pause", "Auto-pause, in Health & Motion."),
                ]
            ),
            Entry(
                question: "What if the app closes during a run?",
                answer: [
                    "Your run isn't lost. If iOS closes Wind Run mid-run, the next time it opens it finishes that run at its last GPS reading, so it shows in your list. Wind Run saves as it goes, so very little is lost.",
                    "On Apple Watch, the run carries on: Wind Run picks it up again from the workout watchOS kept going.",
                ]
            ),
            Entry(
                question: "How do I delete a run?",
                answer: [
                    "Open the run and delete it from its page. If the run was saved to Apple Health, you can delete it from Health too, or keep it there.",
                    "If the run counted toward a coach plan, the coach simply takes it out of that week.",
                    shot("run-detail-more", "Delete is in the run's ••• menu."),
                ]
            ),
        ]),
        Topic(title: "The Coach", entries: [
            Entry(
                question: "What does the coach do?",
                answer: [
                    "There are two coaches, one plan at a time. Go further builds your weekly distance up to a peak week by your event's date, safely, and your weekly climb when your event has hills. Go faster makes you faster at a race distance (see below).",
                    "For Go further, you pick the event, from a 5K to a 50K or your own distance, its date and its climb. Your peak week is always 1.5 times the event's distance and climb, and never under 16 km (10 mi). The coach splits each week into runs on the days you choose.",
                ]
            ),
            Entry(
                question: "How do I set up a plan?",
                answer: [
                    "Open the Coach tab and pick Go further to build your weekly distance, or Go faster to run a race distance faster. One plan runs at a time.",
                    "Go further's setup is one form: your event, its date, the days you run, your usual long day, and how long to ease off before race day. The date is optional: without one, the plan is one 8-week block. Your weekly distance and climb right now are filled in from the last 4 weeks of runs, including ones other apps saved to Apple Health, and you can change them.",
                    "A timeline under the form shows when you'd reach your peak week, at 10% a week and at 5% a week, and redraws as you change anything.",
                    "If even 10% a week can't get you there, the plan still starts. It says your goal is ambitious and that you may need to walk some of your event.",
                    "Once the plan starts, runs recorded with Wind Run count toward each week, and so do runs other apps save to Apple Health (once you've allowed Wind Run to read them) and runs you log with I ran this elsewhere.",
                    shot("coach-start", "Go further or Go faster, on the Coach tab."),
                ]
            ),
            Entry(
                question: "How does the coach plan each week?",
                answer: [
                    "Every week runs the same loop. You run, and when the week ends, the coach looks at how it went and plans the next one.",
                    .figure(.weeklyLoop),
                    "Each building week grows by what it takes to reach your peak week in time, from 5% to 10%. It never grows more than 10%, and once you reach your peak, you stay there.",
                ]
            ),
            Entry(
                question: "Why are some weeks easier?",
                answer: [
                    "Every 4th week is an easy week, 25% under the building week before it. It gives your body time to catch up on the work, so you start the next weeks fresher. Here's how a plan can build up:",
                    .figure(.buildUp),
                    "You can space easy weeks every 3 to 6 weeks in Plan settings, or tap the weeks you want. The week of your event is always an easy one, and the event itself counts toward it.",
                    "Before race day you ease off for 1 or 2 weeks: 2 for anything longer than a 10K, 1 for a 5K or 10K, and you can change it. With 2, the week before your event is a taper week: half your last building week, all easy runs, with no long run.",
                ]
            ),
            Entry(
                question: "How is my week split into runs?",
                answer: [
                    "The long run comes first, on your usual long day, and takes the biggest share. The run after it is the shortest, to help you recover.",
                    .figure(.weekSplit),
                    "With 5 or more run days, the long run gets twice the share of each of the others.",
                    "Runs can be done in any order. Tap Do today next to another day's run, and it swaps days with today's.",
                    "You can move one week's long run from that week's page, and change your usual long day in Plan settings. The last seven days before your event are only easy runs and rest, and a taper week has no long run.",
                    "A long run never goes past 20 mi (32 km). On bigger weeks the rest moves to the run after it, so it becomes a back-to-back run.",
                ]
            ),
            Entry(
                question: "What if I want to run faster?",
                answer: [
                    "Pick Go faster on the Coach tab. Choose a 5K, 10K, half or marathon and a target time. Your time now is filled in from your best runs over the last 6 months. With none at that distance, week 1 starts with a speed trial that sets your paces.",
                    "Go faster keeps your weekly distance about where it is and adds speed sessions: threshold, VO2max, hills, short reps and race pace, one a week on 3 run days and two from the second block on 4 or more. Paces come from your time now, never from your target.",
                    "Plans run in 8-week blocks. Week 4 is easy, and week 8 is easy and ends with a time trial that moves your paces up. With no race date, the plan is one block.",
                    "Haven't run the distance yet? Pick Work up to it first and Go further builds you up to it, then hands the plan back to Go faster once a run covers it. If you pick Go and your long runs fall short two weeks in, the plan offers the same switch. Either way your weeks, target and race day stay.",
                    "Go further doesn't add speed sessions: building distance and getting faster each get their own coach. Not feeling it today? Change workout turns that day's session into an easy run, or back again.",
                ]
            ),
            Entry(
                question: "How does the coach compare my time with other runners?",
                answer: [
                    "It looks your time up in published tables of race finish times for the 5K, 10K, half marathon and marathon, from RunRepeat's 35 million results. That gives the share of finishers you're faster than.",
                    "Tap Compare with to add your birthday and sex, by hand or from Apple Health, and it compares you with runners your age, using Brian Rock's 5K times by age and RunRepeat's marathon times by age. Both stay on your iPhone.",
                    "Wind Run only keeps the summary tables, never anyone's race result. It isn't affiliated with RunRepeat or Brian Rock, and the comparison is a rough estimate, not a ranking. Thanks to them for publishing their numbers.",
                ],
                sources: FinisherDataSources.all.map { Source(title: $0.name, url: $0.url) }
            ),
            Entry(
                question: "What if I miss runs?",
                answer: [
                    "Life happens. Miss a run and the rest of the week's distance is shared over the runs you have left, within limits.",
                    "A week counts as done once you've run 90% of it. Under that, the next building week stays the same instead of growing. Under half, two weeks running, and the plan starts again from what you've really run lately.",
                    "Short on time? Make this run 25% shorter takes 25% off a run, and off that week's target with it.",
                ]
            ),
            Entry(
                question: "What happens if I get hurt?",
                answer: [
                    "Tap the bandage button at the top of the Coach tab, or Report injury on a run's page, and pick how bad it is. The coach never diagnoses anything: it only changes your plan.",
                    .figure(.injury),
                    "After an injury, the plan builds again from the shorter weeks you ran, not from your mileage before it. You can change the weeks back to suit you.",
                    "The coach only changes your training. If pain is severe or doesn't go away, stop and see a doctor or physio.",
                    shot("coach-report-injury", "The bandage button reports an injury."),
                ]
            ),
            Entry(
                question: "How does the coach use heart rate?",
                answer: [
                    "It's optional, and your plan works without it. With heart rate on, easy and long runs tell you to ease off a little when your heart rate stays over your easy ceiling for a minute.",
                    "It only ever says to ease off. It never tells you to speed up.",
                ]
            ),
        ]),
        Topic(title: "Coach progression", entries: [
            Entry(
                question: "How fast does my weekly distance grow?",
                answer: [
                    "Progression starts with your usual weekly distance, with a minimum starting base of 5 km. For a hilly event, the starting climb is at least one tenth of your peak weekly climb.",
                    "The coach counts the building weeks left before your event. It works out the percentage increase that, repeated over those weeks, would take you from your current base to your peak. Distance and climb each get their own calculation.",
                    .figure(.growthRate),
                    "With plenty of time, the plan grows by at least 5% per building week until it reaches the peak. With little time, it caps growth at 10%, even if that leaves you short on event day. The final increase can be smaller so you land exactly on the peak. If you already run more than the peak, the coach keeps your base."
                ]
            ),
            Entry(
                question: "Which distance do I build from after an easy week?",
                answer: [
                    "The coach remembers your last building target. It uses that distance twice, first to set the lighter week and again when building resumes.",
                    .figure(.easyBase),
                    "In this example, the move from 15 km to 22 km looks like a big jump. The increase is 2 km above the previous 20 km building target. A hold would bring you back to 20 km."
                ]
            ),
            Entry(
                question: "What makes my next building week grow, hold, or restart?",
                answer: [
                    "At the end of a full building or holding week, the coach divides the distance you ran by that week's adjusted target. An extra run counts. Shortening a planned run lowers the target. Your pace and climb do not enter this completion calculation.",
                    .figure(.completion),
                    "Below 90%, the next building week repeats the base. Exactly half counts as a hold. Below half on two successive building or holding weeks, the coach resets the base using your average recorded distance and climb across the last four closed weeks, or all closed weeks if there are fewer. It applies the starting minimums and caps each value at its previous base.",
                    "A scheduled easy week leaves this check pending. A partial first week is skipped, so joining a plan midweek cannot trigger a hold."
                ]
            ),
        ]),
        Topic(title: "Your Runs", entries: [
            Entry(
                question: "What can I search for?",
                answer: [
                    "Open the Map tab and tap History. Type the way you'd say it: \"runs in Forest Park\", \"fastest 5K this year\", \"morning runs over 5 miles\", \"rainy runs\", or \"intervals last month\".",
                    "Search knows places, dates, times of day, distances, your best efforts, the weather and runs that went the same way. Close spellings still match, and if nothing matches exactly, it shows what comes close and why.",
                    "A starred result shows a featured personal record. Tap the count beside it to see the other records and their dates.",
                    shot("map-history", "The History card opens Search."),
                ]
            ),
            Entry(
                question: "Does search send my runs anywhere?",
                answer: [
                    "No. Everything search knows is worked out on your iPhone. For US runs, the parks, neighborhoods and towns come from map data built into the app, skipping the first and last 250 m of every run so your home is never one of them.",
                    "For a run outside the US, Wind Run asks Apple Maps once for the town at a random spot 50 to 150 m from the start, never the start itself.",
                    "On iPhones with Apple Intelligence, search can also use Apple's on-device model to read longer searches. It only sees what you typed, and it runs on your iPhone. Turn it off in Settings › Personalization.",
                ]
            ),
            Entry(
                question: "How does weather for runs work?",
                answer: [
                    "Turn on Weather for Runs in Settings › Your Data. After each run, Wind Run asks Apple Weather once for its temperature, sky, wind and humidity.",
                    "It sends only the middle of a square about 5 km across that your run started in, and the time, never your route or where you started. The weather shows on the run's map, and you can search by it.",
                    shot("settings-weather", "Weather for Runs, in Your Data."),
                ]
            ),
            Entry(
                question: "Can I compare runs?",
                answer: [
                    "Yes. On the Search page, open Workout trends and comparisons to see how your runs, rides and workouts stack up over time.",
                    shot("search-trends", "Workout trends and comparisons."),
                ]
            ),
        ]),
        Topic(title: "Measuring Your Runs", entries: [
            Entry(
                question: "How is distance measured?",
                answer: [
                    "From GPS, but not by joining the dots. At running pace, GPS readings a second apart are about as far apart as the error in each one, so adding up straight lines reads several percent long.",
                    "Instead, Wind Run adds up the speed your iPhone or watch measures from the satellite signal, second by second. Readings that jump further than a runner could go are thrown out.",
                ]
            ),
            Entry(
                question: "Why is my distance different from another watch?",
                answer: [
                    "Every device measures a little differently, and GPS is weaker under trees, between tall buildings and in tunnels. A few percent either way is normal.",
                    "With heart rate on, Wind Run also keeps Apple's own distance for each run, shown in its details, so you can compare. If something looks well off, Check Sensors in Settings › Health & Motion shows how good your GPS signal is.",
                ]
            ),
            Entry(
                question: "How are calories worked out?",
                answer: [
                    "From your weight, your pace and the hills. Each run is read 100 m at a time, using research on how much energy running and walking take on slopes. Slow stretches count as walking.",
                    "Hills come from your iPhone's barometer when Motion & Fitness is allowed, which also gives each run its climb and elevation chart. Your weight comes from Apple Health, or you can type it in Settings › Personalization.",
                    "Rides use their speed and moving time instead.",
                ],
                sources: [
                    Source(
                        title: "Minetti 2002: energy cost of running on slopes",
                        url: URL(string: "https://doi.org/10.1152/japplphysiol.01177.2001")!
                    ),
                    Source(
                        title: "2024 Adult Compendium: bicycling",
                        url: URL(string: "https://pacompendium.com/bicycling/")!
                    ),
                ]
            ),
            Entry(
                question: "What can measure my heart rate?",
                answer: [
                    "An Apple Watch, AirPods Pro 3, Powerbeats Pro 2, or a Bluetooth chest strap paired in iOS Settings. Turn on heart rate in Settings › Health & Motion. It's off until you do.",
                    "Each run shows your heart rate live, and charts it over the whole run afterwards.",
                    shot("settings-heart-rate", "Heart rate, in Health & Motion."),
                ]
            ),
            Entry(
                question: "No heart rate, GPS or steps on a run?",
                answer: [
                    "Open Settings › Health & Motion › Check Sensors. It shows what's set up and what's missing, with a way to fix each one.",
                    "Its live test runs for a minute so you can see readings come in. Nothing from the test is saved to Health or your runs, and GPS shows only how accurate it is, never where you are.",
                    shot("settings-check-sensors", "Check Sensors, in Health & Motion."),
                ]
            ),
        ]),
        Topic(title: "Apple Watch and Health", entries: [
            Entry(
                question: "Does it work on Apple Watch?",
                answer: [
                    "Yes. Start a free run, a saved workout or today's coach workout on your watch. It records the run itself and sends it to your iPhone when you're done. A run started on your watch shows live on your iPhone too.",
                    "Build workouts and set up the coach on your iPhone. Your saved workouts and today's coach workouts pass straight to your watch, along with settings like units, call-outs and haptics.",
                ]
            ),
            Entry(
                question: "Can my runs go to Apple Health?",
                answer: [
                    "Yes, if you'd like. Turn on Save workouts to Health in Settings › Health & Motion. Each finished run or ride is added to Health with its distance, pauses, route and calories.",
                    "It's off until you turn it on. Turning it off stops new runs from being saved, and workouts already in Health stay there.",
                    shot("settings-health", "Save workouts to Health, in Health & Motion."),
                ]
            ),
            Entry(
                question: "What's on my Lock Screen during a run?",
                answer: [
                    "A Live Activity, on your Lock Screen and in the Dynamic Island. It shows your display's numbers and the step you're on, with Pause and Resume, and Next for a step that waits for you.",
                    "When you finish, your final numbers stay for 15 minutes. It's all updated on your iPhone, with no server.",
                ]
            ),
        ]),
        Topic(title: "Your Data", entries: [
            Entry(
                question: "How do I move to a new iPhone?",
                answer: [
                    "Turn on iCloud Sync in Settings › Your Data. Your runs, routes, plans and settings are kept in your own private iCloud, so a new iPhone picks up where you left off. Only your Apple Account can read that copy.",
                    "Turning iCloud Sync off asks whether to delete that copy or keep it. Your runs stay on your iPhone.",
                    shot("settings-icloud", "iCloud Sync, in Your Data."),
                ]
            ),
            Entry(
                question: "Can I export my runs?",
                answer: [
                    "Yes. Settings › Your Data › Export Runs saves spreadsheet files of your runs and their GPS readings, for looking at them yourself.",
                    "They say nothing about where or when you ran, or who you are: no locations, dates, times, heart rate, names or weight. GPS readings near where each run starts and finishes are left out too.",
                    shot("settings-export", "Export Runs, in Your Data."),
                ]
            ),
            Entry(
                question: "What does Starting Point do?",
                answer: [
                    "It chooses what your exports hide, so they can't lead anyone to your home. Hide the first and last stretch of every run, anywhere from 100 m to 1 km, or pin places on a map to hide, such as home or work.",
                    "Find it in Settings › Your Data. Pins never go in an export.",
                    shot("settings-starting-point", "Starting Point, in Your Data."),
                ]
            ),
            Entry(
                question: "What's Trace logging?",
                answer: [
                    "A tool for reporting a problem, in Settings › Developer Tool. While it's on, Wind Run records what happens in the app to files on your iPhone, so you can share them with a bug report.",
                    "Leave it off unless you need it. The files leave out places, clock times, typed words, names, heart rate and weight, and they never leave your iPhone unless you share them. Turning it off deletes them.",
                    shot("settings-trace", "Trace logging, in Developer Tool."),
                ]
            ),
        ]),
    ]
}
