//
//  FAQ+Controls.swift
//  Wind Run
//
//  The FAQ's screen-by-screen questions: one for every button, option and setting, each with a screenshot of
//  where to find it. They come after the questions in FAQ.swift, so the page reads big picture first.
//  docs/faq/faq-code.json ties each question to the code it explains; scripts/faq/faq_code.py check says
//  which answers to review after that code changes.
//

import Foundation

extension FAQ {
    static let controlTopics: [Topic] = [
        Topic(title: "First Open", entries: [
            Entry(
                question: "What's the setup page when I first open Wind Run?",
                answer: [
                    "One page with the choices worth making before your first run: your units and weight, heart rate during runs, saving workouts to Health, and steps, cadence and auto-pause.",
                    "Tap Continue and Apple asks once for everything you turned on. Tap Not Now to skip it all. You can change any of them later in Settings.",
                    shot("first-open-setup", "Continue saves your choices. Not Now skips them."),
                ]
            ),
            Entry(
                question: "Why does Wind Run ask if I'm 18 or older?",
                answer: [
                    "Wind Run is for adults. Where the law asks for it, Apple asks whether to share your age range with Wind Run.",
                    "Wind Run only learns whether you're 18 or older, never your age or where you are, and keeps that on your iPhone. Your Apple Watch takes your iPhone's answer. A newly paired watch asks your iPhone for it by itself, so keep your iPhone nearby.",
                ]
            ),
        ]),
        Topic(title: "The Run Tab", entries: [
            Entry(
                question: "What's on the Run tab?",
                answer: [
                    "Start Run, the big circle, starts a run straight away.",
                    "With a coach plan, a row under it shows your coach's day. On a run day it shows today's run, such as Coach's run: 6.0 km, and tapping it opens that workout so you can start it. On a rest day, a day you've already run, or while your plan is paused or hasn't started, it says so, such as Rest day or Done today, with your next run, and tapping it opens the Coach tab.",
                    "Under that, History lists the runs you've done by month. Tap one to open it.",
                    shot("run-start", "Start Run starts a run straight away."),
                ]
            ),
            Entry(
                question: "What do the GPS, heart rate and steps chips mean?",
                answer: [
                    "The small chips under the start buttons say whether GPS, heart rate and steps are ready. They check while the Run tab is on screen and stop after two minutes to save battery. Tap a chip to check again.",
                    "If something needs fixing before you run, a line under them says what, with a button to Check Sensors. A treadmill run leaves GPS out, since it doesn't use it.",
                    shot("run-chips", "The chips under the start buttons."),
                ]
            ),
            Entry(
                question: "What are Trends?",
                answer: [
                    "Tap Trends at the top of History on the Run tab. It shows your weekly distance or moving time. Under Repeat workouts, you can compare workouts you've done at least twice, including Free runs.",
                    "The same page opens from Workout trends and comparisons on the Search page.",
                    shot("run-trends", "Trends, above your runs."),
                ]
            ),
        ]),
        Topic(title: "During a Run", entries: [
            Entry(
                question: "How do I pause or finish?",
                answer: [
                    "Tap Pause, in the middle of the run screen. While you're paused, three buttons take its place: Discard, Resume and Finish.",
                    "Finish is in the ••• menu at the top too. Wind Run asks before it finishes, so a bump in your pocket can't end your run.",
                    shot("active-paused", "Paused: Discard, Resume and Finish."),
                ]
            ),
            Entry(
                question: "What's in the run screen's ••• menu?",
                answer: [
                    "Mute voice silences call-outs for the rest of this run, and Unmute voice brings them back. Skip step moves on to the next step of a workout. Finish and Discard end the run.",
                    shot("active-menu", "The ••• menu at the top right."),
                ]
            ),
            Entry(
                question: "Can I leave the run screen during a run?",
                answer: [
                    "Yes. Tap the back button at the top left. Your run keeps going while you look at the rest of the app.",
                    "A pill at the top, such as Return to Run, shows your running time. Tap it to go back to the run screen.",
                    shot("return-pill", "Tap the pill to go back to your run."),
                ]
            ),
            Entry(
                question: "How do I move to the next step of a workout?",
                answer: [
                    "Most steps move on by themselves, after their time or distance or at their waypoint. A step that ends when you tap Next waits for you: tap Next on the run screen, on the Lock Screen or on your watch.",
                    "To move on early, open the ••• menu and tap Skip step. The list of steps on the run screen shows which are done, which you're on and which come next.",
                    shot("active-steps", "The steps of your workout."),
                ]
            ),
            Entry(
                question: "What do the notices on the run screen mean?",
                answer: [
                    "A notice says when something is stopping your run from measuring well: weak GPS, Location or Precise Location turned off, no heart rate coming in, heart rate taken over by another workout app, or no step counter on a treadmill run.",
                    "Tap the notice to see what to do. Where a switch can fix it, such as Location, the notice has a Turn On button. Your run keeps going either way.",
                    shot("active-notice", "A notice under the numbers."),
                ]
            ),
            Entry(
                question: "Can I throw a run away instead of saving it?",
                answer: [
                    "Yes. Pause and tap Discard, or open the ••• menu and tap Discard. Wind Run asks first, and a discarded run is gone for good.",
                    "If you finish a run that's very short, Wind Run asks whether to save it or discard it.",
                ]
            ),
        ]),
        Topic(title: "The Workout Tab", entries: [
            Entry(
                question: "What are Distance Run, Timed Run and Free Run?",
                answer: [
                    "Ready-made workouts at the top of the Workout tab. Distance Run asks how far, by the kilometer or mile or as a 5K, 10K, half or marathon. Timed Run asks how long. Free Run just runs until you finish.",
                    "Each opens a When you're ready page with a Start button. Distance Run and Timed Run remember what you picked last time.",
                    "Treadmill, Cycling and Hike are there too.",
                    shot("workouts-builtins", "The ready-made workouts."),
                ]
            ),
            Entry(
                question: "How do treadmill runs work?",
                answer: [
                    "Tap Treadmill on the Workout tab, or on your watch. There's no GPS indoors, so distance comes from your steps, which needs Motion & Fitness allowed.",
                    "When you finish, Wind Run asks whether the distance matches the treadmill's, and keeps your number if you change it. Once three treadmill runs in a row match closely, it stops asking. You can still fix a run's distance later from the ••• menu on its page, with Edit Distance.",
                    shot("workouts-treadmill", "Treadmill, on the Workout tab."),
                ]
            ),
            Entry(
                question: "Can I record a ride or a hike?",
                answer: [
                    "Yes. Tap Cycling or Hike on the Workout tab or your watch. Each starts with a display made for it, and rides call out speed instead of pace.",
                    "When you build your own workout, Workout Type chooses whether it's a run, a ride, a hike or a treadmill run.",
                    shot("builder-type", "Workout Type, in the workout builder."),
                ]
            ),
            Entry(
                question: "How do I edit or delete a workout I built?",
                answer: [
                    "Swipe it left on the Workout tab and tap Edit or Delete, or touch and hold it. You can also open it and tap Edit.",
                    "Deleting asks first. Runs you've done with the workout keep their steps.",
                    shot("workouts-swipe", "Swipe left for Edit and Delete."),
                ]
            ),
            Entry(
                question: "How do I change a workout's icon?",
                answer: [
                    "Wind Run picks an icon from the workout's name as you type it, so \"Hill Repeats\" gets a hill. To choose your own, tap the icon in the workout builder and search hundreds of activities.",
                    "Treadmill workouts always use the treadmill icon, and no other workout can.",
                    shot("builder-icon", "Tap the icon to choose your own."),
                ]
            ),
            Entry(
                question: "How do I add a target pace?",
                answer: [
                    "In the workout builder, tap Add target pace. Pick one pace or a range, from faster to slower. It applies to the main workout only.",
                    "During the run, your current pace shows the target under it. To take it out, open the target pace and tap Remove target pace.",
                    shot("builder-pace", "Add target pace, in the workout builder."),
                ]
            ),
            Entry(
                question: "How do I set up waypoint intervals?",
                answer: [
                    "In the workout builder, pick Waypoint for how a step or the intervals end. Each leg then has Set location on map: tap it, then search for a place or address, or tap or hold the map to drop a pin. You can rename a waypoint, pick the effort to it, or remove it.",
                    "Turn on Return to starting point to finish back where you began. Once a workout has waypoint legs, Edit waypoint legs lets you add more, reorder them, fill in a ready-made route from Route examples, and Preview the route before you run it.",
                    "Waypoint workouts start from wherever you are when you tap Start.",
                    shot("builder-waypoint", "Set location on map, for each waypoint leg."),
                ]
            ),
            Entry(
                question: "What's a PowerJack Run?",
                answer: [
                    "A run handed over from the PowerJack app as one step of a PowerJack workout. It waits under PowerJack Run at the top of the Workout tab, and on your watch.",
                    "Once you save the run, PowerJack marks that step done, and Back to PowerJack takes you back to your workout.",
                ]
            ),
        ]),
        Topic(title: "Displays", entries: [
            Entry(
                question: "How do I change what a spot on the run screen shows?",
                answer: [
                    "Open the Workout tab's ••• menu, tap Displays, then tap a display. Tap any of the six spots in its preview and pick what it shows. Picking something another spot already shows swaps the two.",
                    "Changes save as you make them, and follow you to your watch and your other devices. Reset to Standard puts all six spots back.",
                    shot("edit-display-spot", "Tap a spot to change it."),
                ]
            ),
            Entry(
                question: "Can I see how a display looks on my watch or Lock Screen?",
                answer: [
                    "Yes. In Edit Display, the picker above the preview switches it between iPhone, Watch and Lock Screen, with sample numbers.",
                    shot("edit-display-device", "Switch the preview between devices."),
                ]
            ),
            Entry(
                question: "How do I make a display my default, copy it or delete it?",
                answer: [
                    "In Displays, swipe a display to make it the default or delete it. The default shows on any run that doesn't pick another. Duplicate, in Edit Display, makes a copy to change.",
                    "Deleting a display that some workouts use asks first, and those workouts go back to the default.",
                    shot("displays-list", "Swipe a display for Make Default or Delete."),
                ]
            ),
            Entry(
                question: "Why does a spot show a dash?",
                answer: [
                    "It has nothing to show yet. Heart rate spots need Heart rate on, cadence and steps need Steps and cadence on, and calories need your weight, all in Settings. Some heart rate spots also need one run with heart rate first.",
                ]
            ),
        ]),
        Topic(title: "Coach Controls", entries: [
            Entry(
                question: "Where are my plan's settings?",
                answer: [
                    "On the Coach tab, tap the settings button at the top right. Plan settings lets you change your run days and your usual long run day, choose how easy weeks are planned, pick how long to ease off before race day, and set heart rate coaching.",
                    "Runs you've done this week stay where they are. What's left of the week is shared over your new days.",
                    shot("coach-plan-settings", "The settings button opens Plan settings."),
                ]
            ),
            Entry(
                question: "What are Ease-off cues and Show only?",
                answer: [
                    "Heart rate choices in Plan settings. Ease-off cues tells you to ease off when your heart rate stays too high on easy and long runs. Show only shows your heart rate and never coaches with it.",
                    "If a medicine or condition affects your heart rate, choose Show only. If you know your maximum from a lab test, enter it to lower the ceiling for easy runs.",
                ]
            ),
            Entry(
                question: "How do I stop a plan?",
                answer: [
                    "Open Plan settings and tap Stop this plan. Wind Run asks first. Your runs stay in your history, and you can start a new plan at any time.",
                    shot("plan-settings-stop", "Stop this plan, at the bottom of Plan settings."),
                ]
            ),
            Entry(
                question: "How do I move this week's long run?",
                answer: [
                    "On the Coach tab, tap Move this week's long run and pick a day. It only moves this week's. To change it for every week, change Usual long run in Plan settings.",
                    shot("coach-move-long-run", "Move this week's long run."),
                ]
            ),
            Entry(
                question: "Can I change a coach workout?",
                answer: [
                    "Open a run that's still to come from your week on the Coach tab and tap Change workout. Make this run 25% shorter takes a quarter off it, and Restore planned distance puts it back.",
                    "For a speed session, Run easy instead turns it into an easy run, and Restore planned effort turns it back.",
                    "Want to do another day's run today? Tap Do today next to it on the Coach tab, and it becomes today's workout on the Run tab and your watch. Today's run moves to its day. Do it today on the run's page starts it straight away.",
                    shot("coach-change-workout", "Change workout, on a run from your week."),
                ]
            ),
            Entry(
                question: "What do the buttons on the injury card do?",
                answer: [
                    "After you report an injury, a card at the top of the Coach tab follows it. For a mild one, tap It's better when it is. After a severe one, tap I'm ready to run again when you're cleared to.",
                    "While you're coming back, Faster or slower sets how many weeks of no running and easier running you get, and how much of your week before the easier weeks hold.",
                ]
            ),
            Entry(
                question: "What happens when my plan ends?",
                answer: [
                    "The Coach tab says well done, with how long you trained and your biggest week. Tap Plan your next event to start a new plan from where you are now.",
                ]
            ),
            Entry(
                question: "How long do I ease off before race day?",
                answer: [
                    "Pick 1 or 2 weeks under Race day, in setup or Plan settings. Anything longer than a 10K starts at 2 weeks, and a 5K or 10K at 1.",
                    "With 1 week, only your event week is lighter. With 2, the week before it is a taper week too: half your last building week, all easy runs, with no long run.",
                ]
            ),
            Entry(
                question: "What if I ran without Wind Run?",
                answer: [
                    "Runs other apps save to Apple Health, such as a Garmin or Apple's Workout app, count on their own once you've let Wind Run read your workouts. They tick off that day's run with their real distance.",
                    "For a run that isn't in Health, open the run on the Coach tab and tap I ran this elsewhere, then type how far you went. A later run counts today and the other runs stay on their days. Remove this run takes it back and puts the run on its own day again.",
                    "Short of the plan? Only the week's total counts: the rest is shared over the week's runs left.",
                ]
            ),
            Entry(
                question: "What's a back-to-back run?",
                answer: [
                    "A long run never goes past 20 mi (32 km), about 3 to 3½ hours. When a big week would make it longer, the rest goes on the run after it. When that's the next day, it's called a back-to-back run.",
                    "Running again on tired legs builds endurance with much less wear than one all-day run. Race day is the only run allowed to be longer.",
                ]
            ),
        ]),
        Topic(title: "A Run's Page", entries: [
            Entry(
                question: "What's on a run's page?",
                answer: [
                    "Its route on a map, its numbers, charts of pace, heart rate, cadence and elevation, and the pace of each mile or kilometer or each workout step.",
                    "Further down: Report injury for a coach run, whether it was saved to Apple Health, Recording details, and Sensors.",
                    shot("run-detail-top", "A run's page."),
                ]
            ),
            Entry(
                question: "What do the route colors mean?",
                answer: [
                    "The route is colored by pace at first, with the key along the bottom. Swipe sideways on the map to color it by cadence or grade instead.",
                    "Tap the map to open it full screen, where you can pan and zoom. There, tap or swipe the key to change the colors.",
                    shot("run-detail-route", "The map's coloring and its key."),
                ]
            ),
            Entry(
                question: "How do I look closer at a chart?",
                answer: [
                    "Tap the expand button on a chart to open it full screen, or turn your iPhone sideways. Pinch to zoom, then drag to pan.",
                    "If the colors are hard to tell apart, turn on Color Blind in Settings › Appearance.",
                    shot("run-detail-chart", "Open a chart full screen."),
                ]
            ),
            Entry(
                question: "Can I share a run?",
                answer: [
                    "Tap Share at the top of the run's page. Wind Run makes a picture of the run's summary to send or save. It shows the run's route, so think about who sees it.",
                    shot("run-detail-share", "Share, at the top right."),
                ]
            ),
            Entry(
                question: "What's in a run's ••• menu?",
                answer: [
                    "Compare puts it side by side with other runs of the same kind. Find Similar Runs looks for nearby routes from the same sport and ranks them by overlap, proximity and length. Open in Maps opens where it started in Apple Maps. Delete Run deletes it.",
                    "A treadmill run has Edit Distance too.",
                    shot("run-detail-more", "The ••• menu at the top right."),
                ]
            ),
            Entry(
                question: "How do I compare runs?",
                answer: [
                    "Open a run and tap Compare to view up to three sessions of the same kind together. Suggestions come first. Each session has the same color on the route map and the charts. Compare pace, heart rate, cadence and climb over the whole run, or work interval by work interval.",
                    shot("run-detail-compare", "Compare, from a run's page."),
                ]
            ),
            Entry(
                question: "What's in Recording details?",
                answer: [
                    "Tap Recording details at the foot of a run's page. It says which device recorded the run, where its heart rate came from, and which device it was sent to.",
                    "With heart rate on, it also shows the distance Apple measured for the same workout, so you can compare it with Wind Run's own GPS measure.",
                    shot("run-detail-recording", "Recording details, at the foot of the page."),
                ]
            ),
            Entry(
                question: "What's the Sensors section on a run?",
                answer: [
                    "It explains anything missing from that run, such as no heart rate or no steps, and why: a switch that was off, a permission, or a sensor that never sent anything. Check Sensors Now opens Check Sensors to fix it.",
                    shot("run-detail-sensors", "Sensors, at the foot of the page."),
                ]
            ),
            Entry(
                question: "Where's the weather for a run?",
                answer: [
                    "With Weather for Runs on, it sits in the corner of the run's map. Tap it for humidity, cloud cover and gusts. For a run from before you turned it on, tap Add Weather on its page.",
                    shot("run-detail-weather", "The weather, on the run's map."),
                ]
            ),
        ]),
        Topic(title: "The Map Tab", entries: [
            Entry(
                question: "What's on the Map tab?",
                answer: [
                    "A map of where your workouts started. Close ones are grouped: tap a group to see the workouts there, and tap one to open it. The location button centers the map on you.",
                    "Tap History below the map to search your workouts.",
                    shot("map-history", "The History card opens Search."),
                ]
            ),
            Entry(
                question: "Where are my running personal records?",
                answer: [
                    "Open Map, tap History, then Personal records. A trophy marks a standing record set in the last 30 days.",
                    "Distance records include your first kilometer or mile according to your units, 5K, 10K, half marathon, marathon, 50K and 100K. Each distance has a fastest time and an elevation-adjusted time when the route has usable heights. It estimates how long that distance would take at the same effort on flat ground. Open the record to see its adjusted pace. The up and down arrows show the climb and descent for the effort that earned each record, in meters or feet according to your units. A dash means elevation was unavailable.",
                    "You can also see your most elevation gained, longest moving time and furthest run. The elevation gain record shows the climb and descent for the entire workout. Open a record and tap its card for the workout summary. Expand Other attempts to see up to ten other workouts, ranked closest to the record first.",
                    shot("running-records", "Running records with recent PRs marked by a trophy."),
                ]
            ),
            Entry(
                question: "How do search filters work?",
                answer: [
                    "When you search, chips under the search bar show how Wind Run read it, such as a place, a date or \"Fastest\". Tap a chip to take it out. A word Wind Run didn't understand shows as Not understood.",
                    "If a place name fits more than one spot, Which Starting Place? asks you to pick. Your recent searches show under Recents until you tap Clear.",
                    shot("search-filters", "The chips under the search bar."),
                ]
            ),
        ]),
        Topic(title: "Settings, One by One", entries: [
            Entry(
                question: "How do I find a setting?",
                answer: [
                    "Type in the search bar at the top of Settings. It finds settings and FAQ answers together. Tap a setting to go to its page, or a question to read its answer.",
                    shot("settings-search", "Search Settings and FAQ."),
                ]
            ),
            Entry(
                question: "How do I change between miles and kilometers?",
                answer: [
                    "Settings › Personalization › Units. Distance, pace, height and weight all follow it, on your watch too.",
                    shot("settings-units", "Units, in Personalization."),
                ]
            ),
            Entry(
                question: "Where do I put in my weight?",
                answer: [
                    "Settings › Personalization › Weight. It's only used to work out calories. A newer weight in Apple Health replaces it.",
                    shot("settings-weight", "Weight, in Personalization."),
                ]
            ),
            Entry(
                question: "What does Use Apple Intelligence for search do?",
                answer: [
                    "On iPhones with Apple Intelligence, it lets search use Apple's on-device model to read longer searches. It only sees what you typed. Turn it off in Settings › Personalization and search still works on every iPhone.",
                    shot("settings-apple-intelligence", "Use Apple Intelligence for search."),
                ]
            ),
            Entry(
                question: "Can I hear call-outs or feel haptics before a run?",
                answer: [
                    "Yes. In Settings › Personalization › Voice Call-outs, tap Hear a sample. Under Haptics, choose where the buzz goes with Buzz on, pick a Pattern, Gentle, Standard or Strong, and tap Feel a sample.",
                    shot("settings-haptics", "Buzz on, Pattern and Feel a sample."),
                ]
            ),
            Entry(
                question: "What does Steps and cadence do?",
                answer: [
                    "It counts your steps and shows your cadence, in steps a minute. It also lets auto-pause wait for your footsteps, and measures treadmill runs. Turn it on in Settings › Health & Motion. iOS asks to allow Motion & Fitness.",
                    shot("settings-steps", "Steps and cadence, in Health & Motion."),
                ]
            ),
            Entry(
                question: "How do I change to dark mode?",
                answer: [
                    "Settings › Appearance. System follows your iPhone's Light or Dark setting, or pick Light or Dark. Apple Watch is always dark.",
                    shot("settings-appearance", "Appearance."),
                ]
            ),
            Entry(
                question: "What does Color Blind do?",
                answer: [
                    "It changes the colors on charts, pace bars and comparison maps. In a comparison, each workout uses the same color on the map and the charts. Find it in Settings › Appearance.",
                    shot("settings-color-blind", "Color Blind, in Appearance."),
                ]
            ),
            Entry(
                question: "How do I import my Strava workouts?",
                answer: [
                    "In Settings › Your Data, open Import Data › Strava and select your account export ZIP from Files. The ZIP includes activity recordings for maps and charts. Choosing activities.csv alone imports summaries.",
                    "Workouts are ready to import automatically unless Wind Run finds a possible duplicate. Review similar distances or elapsed times on the same day in your history or in the export. Open Details to compare the recordings. Choose Import to queue a separate workout or Skip for an extra copy. Turn off Issues only to revisit your choices. Tap the import button at the top to save the batch. View Imported Data in Your Data lists your saved imports. An activity with the same Strava ID is counted once.",
                    "Turn on Fill gaps from Apple Health at the top of the review to look for missing GPS and heart rate for every workout you import. Existing Strava readings are kept.",
                    "Imported workouts appear in History and comparisons. Runs count toward the coach, and workouts with GPS appear on the map.",
                    shot("settings-import-strava", "Import Data, in Your Data."),
                ]
            ),
            Entry(
                question: "What does Clear Cache do?",
                answer: [
                    "It removes what Wind Run worked out to make search and run pages quick, and shows how much space that uses. Your runs and settings aren't touched. Find it in Settings › Your Data.",
                    "After clearing, search works it out again in the background, which can take a few minutes with a long history.",
                    shot("settings-clear-cache", "Clear Cache, in Your Data."),
                ]
            ),
            Entry(
                question: "Which version of Wind Run do I have?",
                answer: [
                    "It's at the bottom of Settings, under About. On Apple Watch, it's at the bottom of the watch app's Settings.",
                    shot("settings-version", "Version, under About."),
                ]
            ),
            Entry(
                question: "What's Offline Map Data?",
                answer: [
                    "Credits for the map data built into the app, which history search uses to name parks, neighborhoods and towns without going online. Find it in Settings › Legal.",
                ]
            ),
            Entry(
                question: "What's Label empty searches?",
                answer: [
                    "A tool for beta testers, in Settings › Developer Tool. When a search finds nothing you expected, it lets you mark it, so the search can be improved. Delete Saved Search Feedback removes what you've marked.",
                    shot("settings-label-searches", "Label empty searches, in Developer Tool."),
                ]
            ),
        ]),
        Topic(title: "Apple Watch Controls", entries: [
            Entry(
                question: "What's on the watch app?",
                answer: [
                    "Today's Workout from your coach, then a free run, a treadmill run, a ride, a hike, a Distance Run and a Timed Run. Under them are your saved workouts, your recent runs and Settings.",
                    "Tapping a workout starts it straight away. Distance Run and Timed Run ask how far or how long first.",
                    shot("watch-home", "Tap a workout to start it."),
                ]
            ),
            Entry(
                question: "How do I pick a distance or time on my watch?",
                answer: [
                    "Tap Distance Run or Timed Run. Turn the Digital Crown, or tap minus and plus, to change it. Presets lists the usual ones, like a 5K or 30 minutes, with a checkmark by the one picked. Then tap Start.",
                    shot("watch-goal", "Turn the Digital Crown or tap minus and plus."),
                ]
            ),
            Entry(
                question: "How do I pause or finish on my watch?",
                answer: [
                    "Swipe to the controls page. Tap Pause, or Next step for a step that waits for you. While you're paused, tap Resume, Finish or Discard.",
                    shot("watch-controls", "The controls page."),
                ]
            ),
            Entry(
                question: "What does Waiting to sync mean on my watch?",
                answer: [
                    "The run is saved on your watch, and goes to your iPhone the next time they can reach each other. You don't need to do anything.",
                    shot("watch-summary", "Waiting to sync, on a run's summary."),
                ]
            ),
            Entry(
                question: "Can I change settings on my watch?",
                answer: [
                    "Yes. The watch app's Settings has units, voice call-outs and haptics, which stay in step with your iPhone, and Save workouts to Health, heart rate and steps, which each device keeps for the runs it records.",
                    "Displays, workouts and the coach are set on your iPhone and passed to your watch.",
                    shot("watch-settings", "Settings, at the bottom of the watch app."),
                ]
            ),
            Entry(
                question: "Can I control a run from my other device?",
                answer: [
                    "Yes. A run started on your watch shows live on your iPhone, and a run started on your iPhone shows on your watch. Pause, Resume and Finish there control the run. Hide puts it out of the way.",
                    "Only the device that started the run records it.",
                ]
            ),
        ]),
    ]

    /// A screenshot answer part with what it points at.
    static func shot(_ name: String, _ caption: String) -> Part {
        .image(Screenshot(name: name, caption: caption))
    }
}
