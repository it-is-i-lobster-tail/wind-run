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
                    "Wind Run records your runs on iPhone and Apple Watch. See your route, follow a workout you made or train for a race with the coach.",
                    "You can also record rides and hikes. Each has its own screen and spoken updates.",
                ]
            ),
            Entry(
                question: "Why was Wind Run made?",
                answer: [
                    "Wind Run keeps training simple. You can head out for a run, build a workout or follow a plan from your first 5K to a marathon.",
                    "There's no feed to check, no account to set up and no ads or tracking. Anyone can read the app's code to see how it works.",
                ]
            ),
            Entry(
                question: "Who is Wind Run for?",
                answer: [
                    "Wind Run is for runners age 18 and up, from beginners to marathoners.",
                    "The coach uses your runs and what you tell it to make a plan. It can't assess your health. If you have an injury or a medical condition, check with a doctor before starting a plan.",
                ]
            ),
            Entry(
                question: "Is my running private?",
                answer: [
                    "Apple can get some location details. For runs outside the US, Wind Run sends Apple Maps a point near the start to find the town. If you turn on Weather for Runs, Apple Weather gets the time and rough starting area.",
                    "Open in Maps sends your starting point to Apple Maps. Share can show your route in a picture. Check the map before sending it.",
                    "Your paired Apple Watch and iPhone share live readings. Your watch sends finished runs to your iPhone. You can also save runs in iCloud or Apple Health.",
                    "PowerJack can read your saved custom workout names, icons and IDs on your iPhone. When you save a PowerJack run, PowerJack can read your active time, distance and finish time. It doesn't get your route or heart rate. The run step can sync through iCloud even with Wind Run's iCloud Sync off.",
                    "Wind Run has no server, ads or tracking. For details, open Wind Run's Settings › Legal › Privacy Policy.",
                ]
            ),
        ]),
        Topic(title: "Running with Wind Run", entries: [
            Entry(
                question: "How do I start a run?",
                answer: [
                    "On the Run tab, tap Start Run. You don't need a goal. If the coach has a run for you today, tap the row below Start Run to open it.",
                    "For a timed run, a distance goal, a treadmill run, a ride, an indoor ride, a hike or a saved workout, open the Workout tab.",
                    "When you're done, tap Pause, then Finish to save or Discard to delete. Confirm your choice. If the run is very short, Finish gives you another chance to discard it.",
                ]
            ),
            Entry(
                question: "Can I build my own workout?",
                answer: [
                    "Yes. On the Workout tab, tap New Workout. Choose a time, a distance, a free run or intervals. You can add a warm-up and a cooldown.",
                    "Pick an exact race distance, like a 5K or half marathon, or set your own. You can also set a target pace, the time you aim to take per mile or kilometer.",
                    "Intervals let you repeat steps. For example, do 5 rounds of 3 minutes of hard running followed by 2 minutes of jogging.",
                    "End each step by time, distance or a spot on the map. You can also set it to wait until you tap Next step on the run screen, Lock Screen or watch. On a walk break, tap Run again.",
                    "Swipe a saved workout to edit or delete it.",
                    shot("workouts-new", "New Workout, on the Workout tab."),
                ]
            ),
            Entry(
                question: "What's a waypoint?",
                answer: [
                    "A waypoint is a spot you pick on the map to end a workout step. For example, mark the park gate to switch from running hard to jogging when you pass it.",
                    "Run past the pin within 20 meters on either side. You don't have to hit the exact spot, but getting close without passing it may leave you on the same step.",
                ]
            ),
            Entry(
                question: "Can I change what the run screen shows?",
                answer: [
                    "Yes. On the Workout tab, tap •••, then Displays. Create a display, edit one or pick your default.",
                    "A display has two large numbers and four smaller ones. There are nearly 30 things to show, including pace, heart rate, time of day and how far you've climbed.",
                    "Your choices carry over to your watch and Lock Screen. You can pick a different display when you edit a workout. Rides and hikes have their own defaults.",
                    shot("workouts-more", "Displays, in the Workout tab's ••• menu."),
                ]
            ),
            Entry(
                question: "How do voice call-outs work?",
                answer: [
                    "Voice call-outs read your progress aloud. Open Wind Run's Settings › Personalization › Voice Call-outs to choose what to hear and how often.",
                    "Each stretch between updates is a split. Choose a distance from ¼ mi to 5 mi (or 250 m to 5 km) or a time from 30 sec to 30 min.",
                    "Current pace tells you how fast you're running now. Average pace covers the whole run so far. Split pace covers just the stretch you finished. You can also hear your pace for the last mile or kilometer.",
                    "Rides use speed and have separate settings. Call-outs work offline. On the iPhone run screen, tap •••, then Mute voice or Unmute voice for this run.",
                    shot("settings-callouts", "Voice Call-outs, in Personalization."),
                ]
            ),
            Entry(
                question: "Can my watch or iPhone buzz?",
                answer: [
                    "Yes. Open Wind Run's Settings › Personalization › Haptics to choose which devices can buzz and how strong the buzz feels. Only the device recording your run buzzes.",
                    "You can feel a buzz when your workout starts, pauses, resumes or is saved, when you change steps and when you reach a goal. A buzz can also remind you to tap Next step or Run again.",
                    "A longer buzz means distance can't be measured or your heart rate stopped coming in. Look at the run screen when you can. You feel it once for each problem in a workout.",
                    "On iPhone runs with the coach's Ease-off cues on, a buzz comes with the reminder to slow down, even with the voice muted.",
                    shot("settings-haptics", "Haptics, in Personalization."),
                ]
            ),
            Entry(
                question: "What does auto-pause do?",
                answer: [
                    "It stops the clock when you stand still and starts it when you move again. Turn it on in Wind Run's Settings › Health & Motion.",
                    "Walking counts as moving. During a planned walk or recovery step, the clock keeps running even if you stop. If you tap Pause yourself, tap Resume to restart.",
                    "With Motion & Fitness access, Wind Run checks for movement even if Steps and cadence is off. If GPS speed is available, it must also show you've stopped. Footsteps restart the clock.",
                    "Rides use speed alone, from your bike sensor if it's connected or from GPS. Outdoor runs and hikes use GPS alone when motion readings are missing. On a treadmill, auto-pause needs motion readings. On an indoor ride, it needs a bike speed sensor.",
                    shot("settings-auto-pause", "Auto-pause, in Health & Motion."),
                ]
            ),
            Entry(
                question: "What if the app closes during a run?",
                answer: [
                    "If you tap Back, recording continues. Tap Return to Run at the top of Wind Run to see the run again.",
                    "If your iPhone closes the app, reopen it. Wind Run ends the run at the last saved GPS, heart rate, step or height reading. That works on a treadmill too, and an indoor ride saves its time as it goes. You lose anything after that. If there are no readings, the run disappears.",
                    "On Apple Watch, Wind Run can pick up the workout if the watch kept it running.",
                ]
            ),
            Entry(
                question: "How do I delete a run?",
                answer: [
                    "On the Run tab, find the run under History and tap it. Tap ••• and choose Delete Run. If Wind Run saved a copy in Apple Health and still has permission to write workouts, you can delete both copies or keep the one in Health.",
                    "If the run counted toward a coach plan, the coach removes it from that week's total.",
                    shot("run-detail-more", "Delete Run is in the run's ••• menu."),
                ]
            ),
        ]),
        Topic(title: "The Coach", entries: [
            Entry(
                question: "What does the coach do?",
                answer: [
                    "Choose Go further to run farther each week or Go faster to improve your race time. You can use one plan at a time.",
                    "With Go further, choose an event from 5K to 50K or enter a custom distance. Event climb is the total height you gain on all the uphills. Look for elevation gain on the race's course page. Leave it at 0 to plan without a climb goal.",
                    "Your peak week is the highest weekly total you aim for. The goal is 1.5 times the event's distance and climb. The distance is never under 16 km (10 mi).",
                    "For a 20 km race with 200 m of climb, you'd aim for 30 km and 300 m of climb across all your runs that week.",
                ]
            ),
            Entry(
                question: "How do I set up a plan?",
                answer: [
                    "Open the Coach tab. Choose Go further to build distance or Go faster to improve your race time.",
                    "For Go further, enter your event and climb. If you have a race date, add it and choose how long to ease off. Without a date, the plan ends with a distance check after 8 weeks.",
                    "Check your weekly distance and climb (total height gained uphill). Wind Run estimates both from your last 4 weeks of runs, including runs in Apple Health. You can edit both.",
                    "The timeline shows when you'd reach your biggest week if you added 5% or 10% each time you increased your distance. If even 10% falls short, you can still start. You may need to walk part of the event.",
                    "For Go faster, choose a race distance, target time and optional race date. Check Your time now or turn on Start with a speed trial to set your training pace with a timed run.",
                    "For either plan, choose your run days and usual long run day. Tap Start my plan.",
                    shot("coach-start", "Choose a goal on the Coach tab."),
                ]
            ),
            Entry(
                question: "How does the coach plan each week?",
                answer: [
                    "Go further starts from your usual weekly distance. With a race date, each week ends on the same weekday as your race. If fewer than 3 days remain in the first week, the plan starts the following week. Without a date, weeks start on the day you begin. Start Tuesday and each week ends Monday.",
                    "In a building week, the coach can raise your weekly goal. A hold repeats that goal. An easy week lowers it for a break.",
                    "Runs from Wind Run and Apple Health count, as do runs you log by hand. At week's end, it checks how much of your goal you ran.",
                    .figure(.weeklyLoop),
                    "The usual increase ranges from 5% to 10%. Your target never grows more than 10% from one building week to the next. Easy weeks don't change that starting point. Growth stops at your peak, the biggest week you aim for.",
                ]
            ),
            Entry(
                question: "Why are some weeks easier?",
                answer: [
                    "Go further gives you time to recover. Every 4th week is an easy week by default. You run 25% less than your last building week. That's the last week you raised or repeated your full distance goal.",
                    .figure(.buildUp),
                    "In Plan settings, schedule an easy week every 3 to 6 weeks or pick specific weeks. The week ending on race day is always lighter. The race counts toward that week's distance.",
                    "You can also taper, or cut back on training, for an extra week before race week. That week has half your last full weekly distance goal and no long run. Go faster sets its own lighter weeks based on your race and training schedule.",
                ]
            ),
            Entry(
                question: "How is my week split into runs?",
                answer: [
                    "Go further starts with your long run day, then counts your other run days in order. For a Sunday long run with Tuesday and Thursday runs, read the chart as Sunday, Tuesday, Thursday.",
                    .figure(.weekSplit),
                    "For 2 to 4 runs, the long run gets the biggest share and the next run gets the smallest. With 5 or more, the long run gets twice the distance of each other run.",
                    "To swap today's run with another one, tap Do today beside the run you want.",
                    "Move a long run on that week's page or change your usual day in Plan settings. There's no long run in a taper week. In the last 7 days before the event, you only have easy runs and rest days.",
                    "The longest training run is 20 mi (32 km). The coach moves any extra distance to the next planned run. If that's the next day, you have back-to-back runs.",
                ]
            ),
            Entry(
                question: "What if I want to run faster?",
                answer: [
                    "On the Coach tab, choose Go faster. Pick a 5K, 10K, half marathon or marathon and set a goal time. Training paces come from Your time now. Check the estimate from your best runs over the last 6 months or enter your own time.",
                    "No time yet? A speed trial in week 1 sets your pace. Warm up, run your best steady effort, then cool down. The timed part is 10 km for a 10K plan and 5 km for all others.",
                    "Weekly distance stays about the same. You practice running hard at a steady pace (threshold), running short hard intervals (VO2max), climbing hills and running at race pace.",
                    "Training follows an 8-week cycle. Weeks 4 and 8 are lighter. A time trial in week 8 checks your progress and can raise your training pace. It's 5 km for a 5K or 10K plan and 10 km for a half marathon or marathon.",
                    "With 3 or more run days, expect one speed workout in a regular training week. From week 9, you can get two if you run at least 4 days. Without a race date, you get one cycle. With a date, the coach cuts back as race day nears.",
                    "New to the distance? Tap Work up to it first. Go further builds your long run until Go faster takes over. The switch takes one run of about 5 km for a 5K, 10 km for a 10K, 16 km for a half marathon or 30 km for a marathon.",
                    "If you tap Go and miss long runs, the coach may offer the same switch after 2 weeks. You keep your race distance, target time, dates and week number.",
                ]
            ),
            Entry(
                question: "How does the coach compare my time with other runners?",
                answer: [
                    "Wind Run estimates what share of finishers you beat. It uses tables from RunRepeat's 35 million results for the 5K, 10K, half marathon and marathon.",
                    "In Go faster setup or on your Go faster plan, tap Compare with below the finish times. Enter your birthday and sex or tap Fill in from Apple Health. Both details stay on your iPhone. For age comparisons, Wind Run uses Brian Rock's 5K data for both 5K and 10K. It uses RunRepeat's marathon data for both the half marathon and marathon.",
                    "This is a rough estimate. Wind Run stores only summary tables and has no ties to RunRepeat or Brian Rock. Thanks to both for sharing their data.",
                ],
                sources: FinisherDataSources.all.map { Source(title: $0.name, url: $0.url) }
            ),
            Entry(
                question: "What if I miss runs?",
                answer: [
                    "Go further spreads missed distance across the runs left that week. Race week stays as planned.",
                    "An easy run can grow up to your long run's usual share of the weekly goal. The long run can take up to half the goal, or its usual share if that's higher. For example, with 3 runs and a 20 km goal, each run tops out at 10 km.",
                    "A week counts as done once you've run 90% of it. Below 90%, the next building week repeats your target. If you run under 50% of your target twice in a row, the coach uses your recent runs to reset it. Easy weeks don't count in this check.",
                    "Short on time? Open an upcoming run on the Coach tab. Tap Change workout, then Make this run 25% shorter. The weekly goal drops by the distance you cut.",
                ]
            ),
            Entry(
                question: "What happens if I get hurt?",
                answer: [
                    "Tap the bandage at the top of the Coach tab or tap Report injury on a run's page. Choose how bad it is. The coach adjusts your plan and can't diagnose an injury.",
                    .figure(.injury),
                    "When you return, the coach uses your shorter weeks to plan the next increase. You can adjust your recovery weeks.",
                    "If pain is severe or lasts, stop and see a doctor or physical therapist.",
                    shot("coach-report-injury", "Tap the bandage to report an injury."),
                ]
            ),
            Entry(
                question: "How does the coach use heart rate?",
                answer: [
                    "To get reminders to slow down, tap settings on the Coach tab. Turn on Heart rate and choose Ease-off cues.",
                    "For easy and long runs, Wind Run sets a limit from your maximum heart rate. It uses 75% of an age estimate or 80% of a maximum seen in races or tests. Your recent easy runs can lower that limit.",
                    "You'll hear a reminder if you stay more than 5 beats per minute above the limit for a minute with a chest strap. With Apple Watch, it's more than 10. Heart rate cues only ask you to slow down.",
                ]
            ),
        ]),
        Topic(title: "Coach progression", entries: [
            Entry(
                question: "How fast does my weekly distance grow?",
                answer: [
                    "Go further usually adds 5% to 10% in each building week, a week when your distance can grow. Week 1 builds from your usual weekly distance or 5 km, whichever is higher.",
                    "For hills, the coach also tracks climb, the total height you gain uphill. It starts from your usual weekly climb or 10% of your peak weekly climb, whichever is higher.",
                    "Your peak is your biggest planned week. The coach works out how much to add each building week to reach it. Distance and climb can grow at different rates.",
                    .figure(.growthRate),
                    "Each bar shows the increase per building week. A full bar means 10%, the most the coach adds. With only 4 building weeks, even 10% takes you from 20 km to about 29.3 km, short of 30 km.",
                    "The last increase can be less than 5% to hit your peak exactly. If you already run farther than your peak, you keep your current distance.",
                ]
            ),
            Entry(
                question: "Which distance do I build from after an easy week?",
                answer: [
                    "Go further uses the last full distance goal before your easy week. The bars show planned distances. A longer bar means a higher weekly goal.",
                    .figure(.easyBase),
                    "Here the coach cuts a 20 km goal to 15 km for an easy week. A 10% increase adds 2 km to the original 20 km. That makes the next goal 22 km. A hold means repeating 20 km.",
                ]
            ),
            Entry(
                question: "What makes my next building week grow, hold, or restart?",
                answer: [
                    "Go further checks how much of your weekly distance goal you ran. At 90% or more, the goal can grow. Below 90%, you normally repeat it. Extra runs count. Shortening a planned run lowers the goal. Pace and climb don't affect this check.",
                    "Here are three examples. A full bar would mean you ran all 20 km.",
                    .figure(.completion),
                    "At 18 km, you hit 90%. At 10 km, you hit exactly half and repeat the goal. At 9 km, you repeat it the first time. Run under half twice in a row and the coach resets your starting point.",
                    "Only full weeks when you build or repeat a goal count for this check. The coach skips easy weeks and a partial first week. An easy week in between doesn't break the streak.",
                    "For a reset, the coach averages your distance and climb over the last 4 finished weeks, including easy weeks and weeks with no runs. If fewer weeks have passed, it uses all of them.",
                    "The minimums are 5 km of running and 10% of your highest planned weekly climb. Neither distance nor climb can rise above its old starting point.",
                ]
            ),
        ]),
        Topic(title: "Your Runs", entries: [
            Entry(
                question: "What can I search for?",
                answer: [
                    "History on the Run tab lists runs by month. To search, tap History on the Map tab. Try “runs in Forest Park”, “fastest 5K this year”, “morning runs over 5 miles”, “rainy runs” or “intervals last month”.",
                    "You can also find runs that followed the same route. Search allows small spelling mistakes. If there's no exact match, it shows close results and explains why.",
                    "A star highlights a personal record in search results. Tap the count beside it for more records. On the Personal records page, a trophy marks a current record set in the last 30 days.",
                    shot("map-history", "The History card opens Search."),
                ]
            ),
            Entry(
                question: "Does search send my runs anywhere?",
                answer: [
                    "For runs outside the US, Wind Run asks Apple Maps for the town once. It sends a random point 50 to 150 m from the start. Apple Maps doesn't get your route or exact starting point from this lookup.",
                    "In the US, Wind Run finds places using built-in maps. It skips points within 250 m of either end of your route.",
                    "Search runs on your iPhone. On supported phones, Apple Intelligence can help with longer searches. It sees only what you type. To turn it off, open Wind Run's Settings › Personalization › Use Apple Intelligence for Search.",
                ]
            ),
            Entry(
                question: "How does weather for runs work?",
                answer: [
                    "If you turn this on, Apple Weather gets the time of your run and a rough location. Wind Run sends the center of a map square about 5 km wide that contains your start. It leaves out your route and exact start.",
                    "In Wind Run, open Settings › Your Data › Weather for Runs. After each run, Wind Run asks once for the temperature, sky, wind and humidity. You can see the weather on the run map and search by it.",
                    shot("settings-weather", "Weather for Runs, in Your Data."),
                ]
            ),
            Entry(
                question: "Can I compare runs?",
                answer: [
                    "Yes. On the Map tab, tap History, then Workout trends and comparisons. You can compare runs, rides and workouts over time.",
                    shot("search-trends", "Workout trends and comparisons."),
                ]
            ),
        ]),
        Topic(title: "Measuring Your Runs", entries: [
            Entry(
                question: "How is distance measured?",
                answer: [
                    "Outdoors, Wind Run measures the length of your GPS route. GPS can place you a few meters to either side of the path. Those small zigzags can make a run look longer.",
                    "Wind Run smooths out the zigzags, skips jumps too far to be real and ignores drift while you stand still.",
                    "On a treadmill, Wind Run uses your steps. Allow Motion & Fitness so it can count them.",
                    "On a ride with a bike speed sensor, Wind Run counts wheel turns instead. Outdoors, GPS fills in if the sensor drops out. For an indoor ride without one, type the distance the bike shows.",
                ]
            ),
            Entry(
                question: "Why is my distance different from another watch?",
                answer: [
                    "Watches can differ by a few percent. Trees, tall buildings and tunnels can weaken the GPS signal. To check yours, open Wind Run's Settings › Health & Motion › Check Sensors.",
                    "If you allow Workouts in Apple Health, your device can also estimate distance from motion and GPS. Open the run and tap Recording details to see Apple's estimate when available. It works even with heart rate off.",
                ]
            ),
            Entry(
                question: "How are calories worked out?",
                answer: [
                    "Wind Run estimates calories from your weight, pace and the hills you cover. It checks each 100 m stretch for slope and counts slow stretches as walking. Outdoor rides use speed and time spent moving. Indoor rides use time alone.",
                    "If you allow Motion & Fitness, your phone's air pressure sensor measures changes in height. Wind Run uses them to show your total climb and draw a chart of the hills.",
                    "Use your weight from Apple Health or enter it in Wind Run's Settings › Personalization.",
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
                    "For Apple Watch heart rate, start the run on your watch. For an iPhone run, use AirPods Pro 3, Powerbeats Pro 2 or a Bluetooth chest strap. Pair the strap in your iPhone's Settings app under Bluetooth.",
                    "Heart rate is off by default. In Wind Run, open Settings on your watch or Settings › Health & Motion on your iPhone. Turn on heart rate where you start your run. You'll see live readings and a chart afterward.",
                    shot("settings-heart-rate", "Heart rate, in Health & Motion."),
                ]
            ),
            Entry(
                question: "No heart rate, GPS or steps on a run?",
                answer: [
                    "Open Wind Run's Settings › Health & Motion › Check Sensors. It shows what's missing and how to fix it.",
                    "Run the one-minute test to see live readings. The GPS test shows accuracy only. The test saves nothing to Apple Health or your runs.",
                    shot("settings-check-sensors", "Check Sensors, in Health & Motion."),
                ]
            ),
        ]),
        Topic(title: "Apple Watch and Health", entries: [
            Entry(
                question: "Does it work on Apple Watch?",
                answer: [
                    "Yes. Start a free run, a saved workout or today's coach workout on your watch. The watch records your run and sends it to your iPhone when you finish. You can also follow along live on your iPhone.",
                    "Build workouts and set up the coach on your iPhone. It sends saved workouts, today's plan and settings like units, spoken updates and buzzes to your watch.",
                ]
            ),
            Entry(
                question: "Can my runs go to Apple Health?",
                answer: [
                    "Yes. In Wind Run, open Settings on your watch or Settings › Health & Motion on your iPhone. Turn on Save workouts to Health where you start your run. It's off by default.",
                    "With your permission, Wind Run saves runs, rides and hikes when you finish. It includes distance, pauses, route and calories when available. Turning this off stops new saves. Past workouts stay in Health.",
                    shot("settings-health", "Save workouts to Health, in Health & Motion."),
                ]
            ),
            Entry(
                question: "What's on my Lock Screen during a run?",
                answer: [
                    "A live panel called a Live Activity shows your chosen numbers and current workout step. Tap Pause or Resume, or tap Next step if the step waits for you. On a walk break, tap Run again.",
                    "You can also see updates in the Dynamic Island on iPhones that have one. Your iPhone handles the updates itself. Your final numbers stay up for 15 minutes.",
                ]
            ),
        ]),
        Topic(title: "Your Data", entries: [
            Entry(
                question: "How do I move to a new iPhone?",
                answer: [
                    "On your old iPhone, open Wind Run's Settings › Your Data and turn on iCloud Sync. Use the same Apple Account on your new iPhone and turn on iCloud Sync there too.",
                    "Wind Run doesn't tell you when syncing finishes. Check for warnings under iCloud Sync. Before you erase the old phone, compare your runs, routes, plans and settings on both phones.",
                    "If you use a bike sensor, add it again on the new iPhone.",
                    "If you turn sync off, you can keep or delete the private iCloud copy. Your runs stay on your phone.",
                    shot("settings-icloud", "iCloud Sync, in Your Data."),
                ]
            ),
            Entry(
                question: "Can I export my runs?",
                answer: [
                    "Yes. Open Wind Run's Settings › Your Data › Export Runs. You get two CSV files to open in a spreadsheet. One lists finished runs. The other lists GPS readings like speed and distance between points.",
                    "Both files leave out locations, dates, clock times, heart rate values, names and weight. Someone who knows the area might still recognize a pattern of stops and distances. By default, Wind Run skips readings within 250 m of either end of each run.",
                    "Share makes a picture instead. It can show your route.",
                    shot("settings-export", "Export Runs, in Your Data."),
                ]
            ),
            Entry(
                question: "What does Starting Point do?",
                answer: [
                    "It hides nearby GPS readings in Export Runs. Open Wind Run's Settings › Your Data › Starting Point.",
                    "By default, it hides readings within 250 m of each run's start and finish. Pick a distance from 100 m to 1 km, or pin places like home or work to hide instead. Pins stay out of the files.",
                    "Your run totals stay the same. This setting doesn't hide the route in pictures you send with Share.",
                    shot("settings-starting-point", "Starting Point, in Your Data."),
                ]
            ),
            Entry(
                question: "What's Trace logging?",
                answer: [
                    "Trace logging saves a record of what the app does so you can share it with a bug report. Leave it off unless you need it. Find it in Wind Run's Settings › Developer Tool.",
                    "The files leave out locations, clock times, words you type, names, heart rate and weight. They stay on your iPhone unless you share them. Turning logging off deletes them.",
                    shot("settings-trace", "Trace logging, in Developer Tool."),
                ]
            ),
        ]),
    ]
}
