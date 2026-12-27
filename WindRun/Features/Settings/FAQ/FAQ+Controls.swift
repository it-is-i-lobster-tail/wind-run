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
                    "Choose miles or kilometers. You can add your weight for calorie estimates, track heart rate and save workouts to Apple Health.",
                    "Step tracking includes cadence (steps per minute). Auto-pause stops the timer when you stop moving.",
                    "Tap Continue to save. Apple asks about Health access now and about location and motion as needed on your first run.",
                    "If you decline Health access, you can still record runs. To allow access later, open iPhone Settings > Privacy & Security > Health > Wind Run.",
                    "Not Now keeps your units and any weight you entered. Other options stay off until you turn them on in Wind Run Settings.",
                    shot("first-open-setup", "Tap Continue to use the features you picked."),
                ]
            ),
            Entry(
                question: "Why does Wind Run ask if I'm 18 or older?",
                answer: [
                    "Wind Run is for adults. Where the law requires an age check, Apple asks if you want to share your age range.",
                    "The check tells Wind Run whether you're 18 or older. It doesn't give the app your exact age or location. Your iPhone saves the result.",
                    "Keep a new Apple Watch near your iPhone so it can get the result automatically.",
                ]
            ),
        ]),
        Topic(title: "The Run Tab", entries: [
            Entry(
                question: "What's on the Run tab?",
                answer: [
                    "Tap the big Start Run button to start a free run right away.",
                    "If you have a coach plan, look below Start Run. Tap today's workout to open it and start when you're ready.",
                    "On a rest day or after today's run, you'll see Rest day or Done today and what's next. The row also tells you if your plan is paused or hasn't started. Tap any of these updates to open the Coach tab.",
                    "History groups past runs by month. Tap a run to see its details.",
                    shot("run-start", "Tap Start Run for a free run or the row below for your coach plan."),
                ]
            ),
            Entry(
                question: "What do the GPS, heart rate and steps chips mean?",
                answer: [
                    "The small buttons under Start Run show if GPS, heart rate and step tracking are ready. GPS tracks your route. Tap any button to check again.",
                    "The check runs while the Run tab is open. It stops after two minutes to save battery.",
                    "If something needs attention, read the message below the buttons and tap Check Sensors. Treadmill runs and indoor rides skip the GPS check.",
                    shot("run-chips", "Tap GPS, heart rate or steps to check again."),
                ]
            ),
            Entry(
                question: "What are Trends?",
                answer: [
                    "Trends shows how far you went or how much time you spent moving each week. Under Repeat workouts, compare workouts you've done at least twice, including free runs.",
                    "On the Run tab, tap Trends next to History. You can also open Workout trends and comparisons from Search.",
                    shot("run-trends", "Look for Trends above your past runs."),
                ]
            ),
        ]),
        Topic(title: "During a Run", entries: [
            Entry(
                question: "How do I pause or finish?",
                answer: [
                    "Tap Pause in the middle of the run screen. Tap Resume to keep going, Finish to save or Discard to delete the run.",
                    "You can also tap ••• at the top and choose Finish Run. Wind Run asks you to confirm before it ends the run.",
                    shot("active-paused", "After you pause, choose Discard, Resume or Finish."),
                ]
            ),
            Entry(
                question: "What's in the run screen's ••• menu?",
                answer: [
                    "If your run has spoken updates, tap Mute voice to stop them for this run. Tap Unmute voice to hear them again.",
                    "Choose Finish Run to save or Discard Run to delete. When paused, you can also choose Skip step if there's another step.",
                    shot("active-menu", "Tap ••• in the top right to open the menu."),
                ]
            ),
            Entry(
                question: "Can I leave the run screen during a run?",
                answer: [
                    "Yes. Tap the back button at the top left. Your run keeps going while you use the rest of the app.",
                    "To get back, tap the button at the top that shows your run time.",
                    shot("return-pill", "Tap Return to Run to see your run again."),
                ]
            ),
            Entry(
                question: "How do I move to the next step of a workout?",
                answer: [
                    "Most steps end at a set time, distance or waypoint (a spot on the map). For steps that wait for you, tap Next step on the run screen, Lock Screen or watch. After a walk break, the button may say Run again.",
                    "To move on early, tap Skip beside Pause. If you're paused, tap ••• and choose Skip step. Skip is available until the last step.",
                    shot("active-steps", "The list shows completed steps, your current step and what's next."),
                ]
            ),
            Entry(
                question: "What do the notices on the run screen mean?",
                answer: [
                    "Tap a warning to see what to do. If you see Turn On, tap it to change the setting. Your run keeps going.",
                    "A notice can mean GPS is weak or Location or Precise Location is off. It can also mean the treadmill run has no step count or the app can't get your heart rate. Another workout app may have taken over heart rate tracking. On a ride, it can mean your bike sensor is sending cadence but not speed.",
                    "A goal notice means you've reached your target. Tap Pause, then Finish when you're ready to stop.",
                    shot("active-notice", "Look below your numbers and tap the notice for help."),
                ]
            ),
            Entry(
                question: "Can I throw a run away instead of saving it?",
                answer: [
                    "Yes. Tap Pause, then Discard. You can also tap ••• and choose Discard Run. Once you confirm, you can't get the run back.",
                    "If you tap Finish after a very short run, Wind Run asks whether to save or discard it.",
                ]
            ),
        ]),
        Topic(title: "The Workout Tab", entries: [
            Entry(
                question: "What are Distance Run, Timed Run and Free Run?",
                answer: [
                    "Distance Run lets you choose miles or kilometers, or pick a 5K, 10K, half marathon or marathon. Timed Run lets you choose how long to run. Free Run has no goal.",
                    "Tap a workout, then tap Start on the When you're ready screen. Distance Run and Timed Run remember your last choice.",
                    "You'll also find Treadmill, Cycling, Indoor Cycling and Hike at the top of the Workout tab.",
                    shot("workouts-builtins", "Pick a workout at the top of the Workout tab."),
                ]
            ),
            Entry(
                question: "How do treadmill runs work?",
                answer: [
                    "Tap Treadmill on the Workout tab or your watch. Allow Motion & Fitness so Wind Run can estimate distance from your steps. It skips GPS.",
                    "After your run, check the estimate. If it differs from the treadmill, enter the treadmill distance. Wind Run saves it for that run. The change won't affect future distance estimates.",
                    "The app stops asking after three runs in a row where you keep the estimate or change it by less than 5%. A change of 5% or more starts the count over.",
                    "To fix the distance later, open the run, tap ••• and choose Edit Distance.",
                    shot("workouts-treadmill", "Tap Treadmill to track an indoor run."),
                ]
            ),
            Entry(
                question: "Can I record a ride or a hike?",
                answer: [
                    "Yes. Tap Cycling or Hike on the Workout tab or your watch. Each has its own display. On rides, spoken updates give your speed instead of your time per mile or kilometer.",
                    "For a custom workout, use Workout Type to choose a run, ride, hike, treadmill run or indoor ride.",
                    shot("builder-type", "Choose Workout Type when you build a workout."),
                ]
            ),
            Entry(
                question: "Can I use a bike speed or cadence sensor?",
                answer: [
                    "Yes, if it's a standard Bluetooth sensor. Open Wind Run's Settings › Health & Motion › Bike Sensor and tap Add Sensor. Spin the wheel or the pedals to wake the sensor, then tap it in the list.",
                    "Pick your tire size too. It's printed on the side of the tire, and it fills in the circumference, which is how far the bike rolls in one full turn of the wheel. To be more exact, measure that yourself and type it in.",
                    "Rides you start on your iPhone then use the sensor for speed and distance. If it drops out, GPS takes over until it's back. Keep your iPhone with you. Your watch shows the readings but can't connect to the sensor itself.",
                    "Some sensors send either speed or cadence. If Wind Run says yours is sending cadence only, change it to speed mode in its maker's app. To see cadence on a ride, add Pedal Cadence to your cycling display.",
                    shot("settings-bike-sensor", "Tap Add Sensor to connect one."),
                ]
            ),
            Entry(
                question: "Can I record a stationary bike or an indoor ride?",
                answer: [
                    "Yes. Tap Indoor Cycling on the Workout tab or your watch. It skips GPS, and Apple Health gets an indoor ride.",
                    "On a trainer, put a bike speed sensor on the wheel that turns, and Wind Run measures your speed and distance. On a gym bike, a cadence sensor on the pedal arm shows how fast you pedal. The sensor connects to your iPhone, so start the ride there.",
                    "When you finish, check the distance or type what the bike shows. With no speed sensor you can tap Skip and save just the time. If your sensor matches the bike to within 5% three rides in a row, the app stops asking.",
                    "Calories go by how long you ride, because the app can't tell how hard the bike is set. To fix the distance later, open the ride, tap ••• and choose Edit Distance.",
                    shot("workouts-indoor-cycling", "Tap Indoor Cycling for a stationary bike."),
                ]
            ),
            Entry(
                question: "How do I edit or delete a workout I built?",
                answer: [
                    "On the Workout tab, swipe left on your workout or touch and hold it. Choose Edit or Delete. You can also open the workout and tap Edit.",
                    "Wind Run asks before deleting the workout. Past runs keep their steps.",
                    shot("workouts-swipe", "Swipe left for Edit and Delete."),
                ]
            ),
            Entry(
                question: "How do I change a workout's icon?",
                answer: [
                    "As you type a name, Wind Run suggests an icon. For example, Hill Repeats gets a hill. Tap the icon in the workout builder to search hundreds of activities.",
                    "The treadmill icon is only for treadmill workouts. You can't change it.",
                    shot("builder-icon", "Tap the icon to choose your own."),
                ]
            ),
            Entry(
                question: "How do I add a target pace?",
                answer: [
                    "In the workout builder, tap Add target pace. Pick a time per mile or kilometer. For a range, enter the smaller time first, like 5:00 to 5:30 per kilometer.",
                    "The target appears during the main running steps. It stays off during warm-up, walks, recovery and cool-down.",
                    "During your run, look below your current pace to see your target. To remove it, open the target in the builder and tap Remove target pace.",
                    shot("builder-pace", "Tap Add target pace to set a goal."),
                ]
            ),
            Entry(
                question: "How do I set up waypoint intervals?",
                answer: [
                    "In the workout builder, choose Waypoint to end a step or interval at a spot on the map.",
                    "Run past the pin within 20 meters on either side. Wind Run uses GPS to check that you pass the pin. Just getting close may leave you on the same step.",
                    "Each leg is the stretch to the next waypoint. Tap Set location on map for each leg. Search for a place or address, or tap or hold the map to drop a pin.",
                    "You can rename or remove a waypoint and choose how hard to run to it.",
                    "Tap Edit waypoint legs to add stops or change their order. Try a route from Route examples or tap Preview to check your route.",
                    "Your route starts where you are when you tap Start. Turn on Return to starting point to finish there too.",
                    shot("builder-waypoint", "Tap Set location on map to choose where each step ends."),
                ]
            ),
            Entry(
                question: "What's a PowerJack Run?",
                answer: [
                    "PowerJack is a separate workout app. Start a workout there that includes a run. PowerJack sends the running step to Wind Run.",
                    "In Wind Run, tap the run under PowerJack Run at the top of the Workout tab or on your watch.",
                    "Save the run so PowerJack can mark the step complete. Tap Back to PowerJack to return to your workout.",
                ]
            ),
        ]),
        Topic(title: "Displays", entries: [
            Entry(
                question: "How do I change what a spot on the run screen shows?",
                answer: [
                    "On the Workout tab, tap •••, then Displays. Tap New Display or choose a saved display below the built-in ones.",
                    "Tap one of the six spots in the preview. Choose what to show there, like distance or heart rate.",
                    "If another spot already shows your choice, the two spots trade places.",
                    "Wind Run saves changes automatically and sends them to your watch and other devices. Reset to Standard restores all six spots.",
                    shot("edit-display-spot", "Tap a spot to choose what it shows."),
                ]
            ),
            Entry(
                question: "Can I see how a display looks on my watch or Lock Screen?",
                answer: [
                    "Yes. On the Workout tab, tap •••, then Displays. Open a saved display or tap New Display. In Edit Display, choose iPhone, Watch or Lock Screen above the preview. You'll see sample numbers.",
                    shot("edit-display-device", "Choose a screen above the preview."),
                ]
            ),
            Entry(
                question: "How do I make a display my default, copy it or delete it?",
                answer: [
                    "On the Workout tab, tap •••, then Displays. Swipe left on a saved display and tap Make Default or Delete. Runs use the default unless you choose another display.",
                    "To delete the current default, make another display the default first. If workouts use the display you're deleting, Wind Run asks you to confirm. Those workouts switch to the default.",
                    "To make a copy, open the display and tap Duplicate.",
                    shot("displays-list", "Swipe left for Make Default or Delete."),
                ]
            ),
            Entry(
                question: "Why does a spot show a dash?",
                answer: [
                    "A dash means a reading is missing. For example, heart rate shows a dash until your sensor sends a reading.",
                    "To check what a spot needs, go to the Workout tab, tap •••, then Displays. Open the display and tap the spot.",
                    "On iPhone, open Wind Run › Settings › Health & Motion. On Apple Watch, open Wind Run › Settings.",
                    "Turn on Heart rate for pulse readings. Heart rate zone may need one completed run with heart rate data.",
                    "For cadence (steps per minute) or stride length, turn on Steps and cadence. For pedal cadence, add a bike sensor that sends it.",
                    "For calories, enter your weight on iPhone in Wind Run › Settings › Personalization › Body.",
                ]
            ),
        ]),
        Topic(title: "Coach Controls", entries: [
            Entry(
                question: "Where are my plan's settings?",
                answer: [
                    "Tap settings at the top right of the Coach tab. In Plan settings, change your run days, long run day and heart rate coaching. Go further also lets you choose easy weeks and how long to ease off before a race.",
                    "Completed runs stay put. The coach splits the remaining distance across your new run days.",
                    shot("coach-plan-settings", "Tap the settings button to open Plan settings."),
                ]
            ),
            Entry(
                question: "What are Ease-off cues and Show only?",
                answer: [
                    "Tap settings on the Coach tab and turn on Heart rate. Choose Ease-off cues for reminders to slow down when your heart rate stays high on easy or long runs. Choose Show only to see your heart rate without reminders.",
                    "If medicine or a health condition affects your heart rate, choose Show only. With Ease-off cues selected, enter a lab result under Lab-tested maximum (bpm). It can lower your limit for easy runs.",
                ]
            ),
            Entry(
                question: "How do I stop a plan?",
                answer: [
                    "In Plan settings, tap Stop this plan and confirm. Your runs stay in your history. You can start a new plan anytime.",
                    shot("plan-settings-stop", "Find Stop this plan at the bottom of Plan settings."),
                ]
            ),
            Entry(
                question: "How do I move this week's long run?",
                answer: [
                    "On the Coach tab, tap Move this week's long run and choose a day. For a lasting change, edit Usual long run in Plan settings.",
                    shot("coach-move-long-run", "Choose a different day for this week only."),
                ]
            ),
            Entry(
                question: "Can I change a coach workout?",
                answer: [
                    "On the Coach tab, open an upcoming run and tap Change workout. Tap Make this run 25% shorter to cut a quarter of the distance. Tap Restore planned distance to undo the change.",
                    "If the menu offers Run easy instead, tap it to skip the faster parts. Tap Restore planned effort to bring them back.",
                    "To swap days, tap Do today beside another run on the Coach tab. That run appears on the Run tab and your watch. Today's run takes its place. To start right away, tap Do it today on the run's page.",
                    shot("coach-change-workout", "Open a planned run to find Change workout."),
                ]
            ),
            Entry(
                question: "What do the buttons on the injury card do?",
                answer: [
                    "Find the injury card at the top of the Coach tab. For a mild injury, tap It's better when the pain clears.",
                    "For a moderate injury, the card asks if you're medically cleared to keep training. Tap Yes only when a doctor or physical therapist clears you. For a severe injury, the plan stays paused until you tap I'm ready to run again.",
                    "Tap Faster or slower to change how many weeks you rest and how many weeks you run less. You can also choose how much of your usual distance to run in those lighter weeks.",
                ]
            ),
            Entry(
                question: "What happens when my plan ends?",
                answer: [
                    "The Coach tab shows how long you trained and your biggest week. Tap Plan your next event to start a new plan from your current level.",
                ]
            ),
            Entry(
                question: "How long do I ease off before race day?",
                answer: [
                    "Race week counts. In Go further, choose 1 or 2 weeks under Race day during setup or in Plan settings. The default is 1 week for a 10K or shorter race and 2 weeks for longer races.",
                    "With 1 week, you ease off in the 7 days ending on race day. With 2, the week before that is a taper week. You run half your last full weekly goal and skip the long run.",
                    "Go faster cuts back on speed work automatically. It allows 1 week for a 5K or 10K, 2 for a half marathon and 3 for a marathon, including race week.",
                ]
            ),
            Entry(
                question: "What if I ran without Wind Run?",
                answer: [
                    "When Apple Health asks during plan setup, let Wind Run read workouts. Runs other apps save to Health count automatically. They mark that day's run as done and count the distance you ran.",
                    "Declined access? Open iPhone Settings > Privacy & Security > Health > Wind Run and allow Wind Run to read Workouts.",
                    "To log a run by hand, open an unfinished run from this week on the Coach tab. Tap I ran this elsewhere, enter the distance and tap Save. You can use a missed run. Without a planned run, you can't add one by hand.",
                    "A missed run counts on its planned day. A future run counts today. Other runs stay put. Tap Remove this run to undo the entry and restore the original date.",
                    "Ran less than planned? The coach checks your weekly total and spreads any extra distance across the runs you have left, within limits.",
                ]
            ),
            Entry(
                question: "What's a back-to-back run?",
                answer: [
                    "Back-to-back runs are runs on two days in a row. Go further limits a long training run to 20 mi (32 km). Any extra distance goes to the next run. If that's the next day, the two runs are back-to-back.",
                    "This lets you practice running on tired legs without doing the whole distance at once. The limit doesn't apply on race day.",
                ]
            ),
        ]),
        Topic(title: "A Run's Page", entries: [
            Entry(
                question: "What's on a run's page?",
                answer: [
                    "On the Run tab, tap a run in the History list to see your route, distance and time. Check your pace for each mile, kilometer or workout step.",
                    "The charts show your pace, heart rate, cadence (steps per minute) and elevation (height above sea level) when available.",
                    "Scroll down to see if the run saved to Apple Health, check Recording details or review Sensors. For a coach run, you can also tap Report injury.",
                    shot("run-detail-top", "Scroll down from the map to see your charts."),
                ]
            ),
            Entry(
                question: "What do the route colors mean?",
                answer: [
                    "The colors show your pace, or how long it took to run a mile or kilometer. Match each color to the key below the route.",
                    "Swipe sideways on the map to see cadence (steps per minute) or grade (how steep each uphill or downhill stretch was).",
                    "Tap the map to open it full screen. Drag to move around or pinch to zoom. Tap or swipe the key to change what the colors show.",
                    shot("run-detail-route", "Use the key to read the colors along your route."),
                ]
            ),
            Entry(
                question: "How do I look closer at a chart?",
                answer: [
                    "Tap the two diagonal arrows on the chart or turn your iPhone sideways to see it full screen. Spread two fingers apart to zoom in. Drag to see another part of the chart.",
                    "If the colors are hard to tell apart, turn on Color Blind in Wind Run's Settings › Appearance.",
                    shot("run-detail-chart", "Tap the expand button for a larger chart."),
                ]
            ),
            Entry(
                question: "Can I share a run?",
                answer: [
                    "Yes. Tap Share at the top right to save or send a picture of your run summary.",
                    "Check the map before you share. Your route could show where you live.",
                    shot("run-detail-share", "Tap Share to save or send your summary."),
                ]
            ),
            Entry(
                question: "What's in a run's ••• menu?",
                answer: [
                    "Compare shows your chosen workouts side by side. On wider screens, look for Compare next to Share.",
                    "Find Similar Runs searches your history for nearby routes in the same sport. It ranks them by shared stretches, how close they are and how well their lengths match.",
                    "Open in Maps shows your starting point in Apple Maps. For a treadmill run or an indoor ride, use Edit Distance to correct the distance.",
                    "Delete Run asks you to confirm before it removes the run. You can't undo this.",
                    shot("run-detail-more", "Tap ••• at the top right for more options."),
                ]
            ),
            Entry(
                question: "How do I compare runs?",
                answer: [
                    "Open a run and tap Compare at the top or in the ••• menu. Choose up to two more workouts, then tap Compare.",
                    "Suggestions match your sport and workout, like free runs, runs with the same goal or repeats of the same plan. You can also search all your workouts.",
                    "Each run has its own color on the map and charts. Compare pace, heart rate, cadence (steps per minute) and climb for the whole run. If you repeat the same interval workout, you can compare each work step between rests.",
                    shot("run-detail-compare", "Use the colors to follow each run across the charts."),
                ]
            ),
            Entry(
                question: "What's in Recording details?",
                answer: [
                    "Tap Recording details near the bottom of the page to see which device recorded your run. It also lists the device that tracked your heart rate, if known. If your watch sent the run to your iPhone, you'll see your iPhone under Sent to.",
                    "With Workouts allowed in Apple Health, the same workout session that tracks heart rate can also measure distance. Apple's distance appears here when available, even with heart rate off. Compare it with the distance at the top of the page.",
                    shot("run-detail-recording", "Tap Recording details to see what recorded your run."),
                ]
            ),
            Entry(
                question: "What's the Sensors section on a run?",
                answer: [
                    "Missing heart rate or step counts? Scroll down to Sensors to see why. A setting may have been off, the app may have needed permission or a sensor may have sent no data. Rides also show how much of the distance your bike sensor measured.",
                    "Tap Check Sensors Now to check for problems before your next run.",
                    shot("run-detail-sensors", "Look under Sensors for missing readings."),
                ]
            ),
            Entry(
                question: "Where's the weather for a run?",
                answer: [
                    "Look in the top right corner of the route map. Tap the weather to see humidity, cloud cover and wind gusts.",
                    "Tap Add Weather if you see it on a run's page. This turns on weather for that run and future runs. You can also turn on Weather for Runs in Wind Run's Settings › Your Data.",
                    "Once it's on, just open an older run. Wind Run looks up the weather for that time near the recorded starting point. Apple Weather records go back to August 1, 2021.",
                    shot("run-detail-weather", "Tap the weather in the corner of the map for details."),
                ]
            ),
        ]),
        Topic(title: "The Map Tab", entries: [
            Entry(
                question: "What's on the Map tab?",
                answer: [
                    "The map shows where you started each workout. Nearby starts appear together. Tap a group, then tap a workout to open it.",
                    "Tap the location button to center the map on you.",
                    "Tap History below the map to search your workouts. To browse a list by month, go to History on the Run tab.",
                    shot("map-history", "Tap History below the map to search."),
                ]
            ),
            Entry(
                question: "Where are my running personal records?",
                answer: [
                    "On the Map tab, tap History, then Personal records. A trophy marks a current record you set in the last 30 days.",
                    "Check your fastest mile or kilometer, depending on your units. You'll also find times for 5K, 10K, half marathon, marathon, 50K and 100K.",
                    "When the route has enough elevation data, you'll see an adjusted time too. It estimates how long you'd take on flat ground at the same effort. Tap that record to see your adjusted pace.",
                    "The arrows show how far you climbed and went downhill during the record stretch, in feet or meters. A dash means that number is missing.",
                    "You can also check your longest moving time, furthest run and most elevation gain. For elevation gain, the arrows cover the whole workout.",
                    "Tap a record, then tap its card to open the workout summary. Expand the list below to see up to ten other attempts, closest to your record first.",
                    shot("running-records", "Look for a trophy next to records set in the last 30 days."),
                ]
            ),
            Entry(
                question: "How do search filters work?",
                answer: [
                    "Look below the search bar to see which filters Wind Run used, like a place, a date or “Fastest”. Tap a filter to remove it. Not understood marks a word Wind Run couldn't match.",
                    "If several places share a name, pick one under Which Starting Place?",
                    "Find past searches under Recents. Tap Clear to remove the list.",
                    shot("search-filters", "Tap a filter below the search bar to remove it."),
                ]
            ),
        ]),
        Topic(title: "Settings, One by One", entries: [
            Entry(
                question: "How do I find a setting?",
                answer: [
                    "In Wind Run, open the Settings tab and type in the search bar at the top. Tap a setting to open its page or a question to read the FAQ answer.",
                    shot("settings-search", "Search for settings and FAQ answers in one place."),
                ]
            ),
            Entry(
                question: "How do I change between miles and kilometers?",
                answer: [
                    "Go to Wind Run's Settings › Personalization › Units and choose miles or kilometers. This also changes the units for pace, height and weight on your iPhone and Apple Watch.",
                    shot("settings-units", "Choose your units under Personalization."),
                ]
            ),
            Entry(
                question: "Where do I put in my weight?",
                answer: [
                    "Go to Wind Run's Settings › Personalization and enter your weight under Body. Wind Run uses it only to estimate calories burned. A newer weight in Apple Health replaces what you entered.",
                    shot("settings-weight", "Look for Weight under Body."),
                ]
            ),
            Entry(
                question: "What does Use Apple Intelligence for search do?",
                answer: [
                    "On supported iPhones, Apple Intelligence helps Wind Run understand longer searches in your workout history. It works on your iPhone and sees only the words you type.",
                    "Turn it off in Wind Run's Settings › Personalization to use standard search. Standard search works on every iPhone.",
                    shot("settings-apple-intelligence", "Find Use Apple Intelligence for search under Personalization."),
                ]
            ),
            Entry(
                question: "Can I hear call-outs or feel haptics before a run?",
                answer: [
                    "Yes. For spoken updates, open Wind Run's Settings › Personalization › Voice Call-outs. Choose how often to hear updates, then tap Hear a sample.",
                    "For vibrations, go back to Personalization and find Haptics. Use Buzz on to choose your device. Under Pattern, choose Gentle, Standard or Strong. Tap Feel a sample.",
                    shot("settings-haptics", "Choose a pattern, then tap Feel a sample."),
                ]
            ),
            Entry(
                question: "What does Steps and cadence do?",
                answer: [
                    "It saves your step count and shows your cadence, or steps per minute.",
                    "Turn on Steps and cadence in Wind Run's Settings › Health & Motion. Allow Motion & Fitness when your iPhone asks.",
                    "Even with this switch off, Wind Run can use footsteps for auto-pause and to estimate treadmill distance.",
                    shot("settings-steps", "Turn on Steps and cadence under Health & Motion."),
                ]
            ),
            Entry(
                question: "How do I change to dark mode?",
                answer: [
                    "Go to Wind Run's Settings › Appearance and choose Dark. Choose Light to switch back or System to follow your iPhone's setting. Apple Watch always uses dark mode.",
                    shot("settings-appearance", "Choose Dark under Appearance."),
                ]
            ),
            Entry(
                question: "What does Color Blind do?",
                answer: [
                    "Turn on Color Blind in Wind Run's Settings › Appearance to change the colors on charts, pace bars and maps that compare runs.",
                    "Each workout keeps the same color across the map and charts so you can follow it.",
                    shot("settings-color-blind", "Turn on Color Blind under Appearance."),
                ]
            ),
            Entry(
                question: "How do I import my Strava workouts?",
                answer: [
                    "Sign in at Strava.com and open Settings › My Account. Under Download your account, choose Get Started, then Request download.",
                    "Use the link Strava emails you to save the ZIP file in Files. Keep it zipped for maps and charts. For summaries only, unzip the file and choose activities.csv inside the folder.",
                    "In Wind Run's Settings › Your Data › Import Data › Strava, tap Choose Strava Export. Pick your file.",
                    "Wind Run selects workouts unless it finds a possible duplicate in your history or the file. It checks for similar distances or total times on the same day. Each Strava activity ID counts once.",
                    "Issues only shows workouts that need a decision. Tap Details to compare. Tap Import beside a workout to select it or Skip to leave it out. Turn off Issues only to see all your choices.",
                    "Turn on Fill gaps from Apple Health to check each workout for a missing route or heart rate data. Wind Run won't replace routes or heart rate readings from Strava.",
                    "After you review every match, tap the Import button at the top to save all selected workouts. Find them under Your Data › View Imported Data.",
                    "Imported workouts appear in History and comparisons. Runs count toward your coach plan. Workouts with GPS routes appear on the map.",
                    shot("settings-import-strava", "Open Import Data under Your Data, then choose Strava."),
                ],
                sources: [
                    Source(
                        title: "Strava's guide to downloading your data",
                        url: URL(string: "https://support.strava.com/hc/en-us/articles/216918437-Exporting-your-Data-and-Bulk-Export")!
                    ),
                ]
            ),
            Entry(
                question: "What does Clear Cache do?",
                answer: [
                    "Wind Run saves temporary files to speed up searches and open run pages faster. Go to Wind Run's Settings › Your Data to see how much space they use. Tap Clear Cache to remove them. Your runs and settings stay the same.",
                    "Wind Run rebuilds the search files in the background. This can take a few minutes if you have lots of workouts.",
                    shot("settings-clear-cache", "Tap Clear Cache to free up space."),
                ]
            ),
            Entry(
                question: "Which version of Wind Run do I have?",
                answer: [
                    "Scroll to the bottom of Settings in Wind Run and look under About. On Apple Watch, scroll to the bottom of Settings in the Wind Run app.",
                    shot("settings-version", "Look for Version under About."),
                ]
            ),
            Entry(
                question: "What's Offline Map Data?",
                answer: [
                    "Open Wind Run's Settings › Legal › Offline Map Data to see who provided the maps built into Wind Run. History search uses this data to name parks, neighborhoods and towns without going online.",
                ]
            ),
            Entry(
                question: "What's Label empty searches?",
                answer: [
                    "Beta testers can turn this on in Wind Run's Settings › Developer Tool. When a search finds nothing, you can say whether you expected a result. This helps improve search.",
                    "Wind Run saves the search words, date and your answer on this device. Tap Delete Saved Search Feedback to remove them.",
                    shot("settings-label-searches", "Find Label empty searches under Developer Tool."),
                ]
            ),
        ]),
        Topic(title: "Apple Watch Controls", entries: [
            Entry(
                question: "What's on the watch app?",
                answer: [
                    "If you have a coach plan, look for Today's Workout. You can also start a free run, treadmill run, ride, indoor ride, hike, Distance Run or Timed Run.",
                    "Scroll down for saved workouts, recent runs and Settings.",
                    "Tap a workout to start right away. Distance Run and Timed Run ask you to set a goal first.",
                    shot("watch-home", "Scroll down to find your saved workouts."),
                ]
            ),
            Entry(
                question: "How do I pick a distance or time on my watch?",
                answer: [
                    "Tap Distance Run or Timed Run. Turn the Digital Crown (the dial on the side of your watch) or tap minus or plus to set your goal.",
                    "For a common goal like a 5K or 30 minutes, tap Presets. A checkmark shows your choice. Tap Start when you're ready.",
                    shot("watch-goal", "Turn the dial or tap minus or plus to change your goal."),
                ]
            ),
            Entry(
                question: "How do I pause or finish on my watch?",
                answer: [
                    "Swipe up to the controls and tap Pause. Tap Resume to keep going, Finish to save or Discard to delete the run.",
                    "If a workout step waits for you, tap Next step when you're ready.",
                    shot("watch-controls", "Swipe up from your run to find Pause."),
                ]
            ),
            Entry(
                question: "What does Waiting to sync mean on my watch?",
                answer: [
                    "Your watch has saved the run. It sends the run to your iPhone automatically when the two devices reconnect.",
                    shot("watch-summary", "Waiting to sync means your iPhone hasn't received the run yet."),
                ]
            ),
            Entry(
                question: "Can I change settings on my watch?",
                answer: [
                    "Yes. Open Wind Run on your watch, scroll down and tap Settings. Changes to units, voice call-outs (spoken updates) and haptics (taps on your wrist) also apply to your iPhone.",
                    "Set Save workouts to Health, heart rate and step tracking on each device. A run uses the settings on the device that records it.",
                    "Set up displays, workouts and your coach plan on your iPhone. Wind Run sends them to your watch.",
                    shot("watch-settings", "Scroll to the bottom of the watch app for Settings."),
                ]
            ),
            Entry(
                question: "Can I control a run from my other device?",
                answer: [
                    "Yes. Start a run on either device. Open Wind Run on the other one. When the devices connect, the live run and its controls appear automatically.",
                    "On the other device, tap Pause, Resume or Finish to control the run. Tap Hide to close the view without ending the run.",
                    "Only the device you started on records the run. You can leave the other device at home.",
                ]
            ),
        ]),
    ]

    /// A screenshot answer part with what it points at.
    static func shot(_ name: String, _ caption: String) -> Part {
        .image(Screenshot(name: name, caption: caption))
    }
}
