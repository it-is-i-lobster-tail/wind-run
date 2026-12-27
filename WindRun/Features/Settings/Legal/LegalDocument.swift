//
//  LegalDocument.swift
//  Wind Run
//

import Foundation

/// A titled legal page shown from Settings → Legal.
///
/// The words here and in `PRIVACY.md` and `TERMS.md` at the top of the repository must match,
/// and `LegalDocumentTests` fails if they don't. Change both, and the date, together.
struct LegalDocument: Hashable {
    struct Section: Hashable {
        let heading: String
        let body: String
    }

    let title: String
    let lastUpdated: String
    let sections: [Section]
}

extension LegalDocument {
    static let privacyPolicy = LegalDocument(
        title: "Privacy Policy",
        lastUpdated: "December 27, 2026",
        sections: [
            Section(
                heading: "The Short Version",
                body: "Wind Run has no accounts, ads, analytics or tracking. The developer never sees your runs or sells your data. Wind Run exchanges data with your paired Apple Watch and makes a list of saved custom workouts available to PowerJack on your iPhone. The sections below explain what the apps share and when Apple services receive data."
            ),
            Section(
                heading: "What Stays on Your Devices",
                body: "Wind Run stores your runs, routes, heart rate readings, steps, workouts, coach plans, injury reports and settings on your devices. Wind Run has no server of its own."
            ),
            Section(
                heading: "Location",
                body: "Wind Run uses your location while you record a run, including with the screen locked, to map and measure it. Your watch sends the route with the finished run to your paired iPhone. Saved workouts can also include map points that your iPhone sends to your watch.\n\nIf you turn on iCloud Sync or Save workouts to Health, the copy can include your route. Open in Maps sends your starting point to Apple Maps. If you use Share, the picture of your run can show your route, even near home. The Starting Point setting only affects Export Runs."
            ),
            Section(
                heading: "Motion & Fitness",
                body: "If you allow Motion & Fitness, Wind Run counts your steps for cadence and, on a treadmill run, for distance, notices when you stop for auto-pause, and reads the barometer to measure hills for climb and calories. These readings are kept with your runs on your device."
            ),
            Section(
                heading: "Apple Health",
                body: "Apple Health is optional and off until you turn it on. With Save workouts to Health on, Wind Run adds each finished run, ride or hike to Health as a workout with its distance, route and calories. With your permission it reads heart rate, resting heart rate, steps, distance, running power, and cycling cadence and power during a workout, your weight for calories, your date of birth and sex for race comparisons, your last 4 weeks of workouts when you set up the coach, and, once you've allowed that, the running workouts other apps save to Health while a coach plan runs, so they count toward its weeks. The coach keeps only which planned run each one ticked off and the week's total distance, never the workout itself. During Strava import review, you can ask Wind Run to check Health for workouts and heart rate around the selected activity. If you enable it, available route and heart-rate readings fill missing data in the imported workout and sync with that workout when iCloud Sync is on. Wind Run uses Health data for these features on your devices. It never sells Health data or uses it for advertising. Deleting a run can also remove its workout from Health when you ask. You can change what Wind Run may read or save at any time in the Health app or in iOS Settings."
            ),
            Section(
                heading: "Age and Sex for Race Comparisons",
                body: "The Speed coach can compare a race time with other finishers, and that works without anything about you. To compare you with runners your own age and sex instead, you can add your birthday and sex in the comparison card. With your permission, Wind Run fills them in from Apple Health, and you can change them by hand at any time or leave them out. They are used only for this comparison, which is worked out on your iPhone from summary tables built into the app. They are kept only on your iPhone and are never sent to the developer or anyone else. They are left out of iCloud Sync, your Apple Watch, exports and trace logs. You can remove them in the comparison card."
            ),
            Section(
                heading: "Heart Rate Devices",
                body: "Heart rate comes through Apple's workout session from your Apple Watch, AirPods Pro 3, Powerbeats Pro 2 or a Bluetooth strap paired in iOS Settings. Each run notes which kinds of device recorded it, by hardware model and software version, never by the name you gave the device."
            ),
            Section(
                heading: "Bike Sensors",
                body: "A Bluetooth bike sensor is optional. Wind Run asks to use Bluetooth only when you tap Add Sensor, and connects only to the sensor you pick, during rides you start on your iPhone and while the Bike Sensor page is open. The sensor's name and Bluetooth identifier stay on that iPhone. Your wheel size is kept with your settings. Each ride keeps how much of its distance the sensor measured and your average cadence, never the sensor's name."
            ),
            Section(
                heading: "iCloud Sync",
                body: "iCloud Sync is off until you turn it on. With it on, Wind Run keeps a copy of your runs, routes, plans and settings, including your weight, heart rate settings and Starting Point pins, in your own private iCloud database, so a new iPhone can pick up where you left off. Only your Apple Account can read that copy, and Apple handles it under Apple's Privacy Policy. When you turn iCloud Sync off, you choose whether to delete the iCloud copy or keep it there."
            ),
            Section(
                heading: "Apple Watch",
                body: "Wind Run uses Apple's Watch Connectivity to exchange data between your iPhone and paired watch, even with iCloud Sync off. The devices share units, displays, voice call-outs, vibration settings, weight for calories and how many recent treadmill and indoor ride distances matched the machine's display. Your iPhone supplies the age check result for both devices. It ignores any copy the watch sends back with its settings. Your iPhone also sends today's coach workouts, saved workouts with their steps and map points, and waiting PowerJack runs to your watch.\n\nThe device where you start a run records it. It can send the other device live updates with the activity, run ID, status, elapsed time, distance, pace, heart rate and pedal cadence when available and the time the update was sent. These updates leave out the route. Live updates and the other device's Pause and Resume buttons need a connection between the devices. If they lose contact, the device you started on keeps recording. A Finish command can wait until the devices reconnect.\n\nWhen you finish on your watch, it sends the run to your iPhone. This can include the route, dates, times, time zone, distance, pauses, workout steps and goals, heart rate, step counts, height readings, calories, device and sensor details, and IDs linking the run to Apple Health, a coach workout or a PowerJack step. The watch keeps the run and retries the transfer until your iPhone confirms it saved the run. With iCloud Sync on, your iPhone also saves the run in your private iCloud database.\n\nThe watch keeps the five newest finished runs, runs from the last 30 days and any runs still waiting for confirmation. When the watch app starts, it removes older confirmed runs outside the newest five."
            ),
            Section(
                heading: "PowerJack",
                body: "PowerJack is a separate workout app. Wind Run automatically puts a list of your saved custom workouts in a folder both apps can read on your iPhone. The list contains each workout's name, icon and ID so you can pick it in PowerJack. This happens even if you never start a PowerJack run. It works without iCloud.\n\nWhen a run step becomes active in a PowerJack workout, the apps use that folder to share the step. The entry includes a step ID, title, status and dates, plus any time or distance goal or saved workout ID. If you start the run from that step and save it, Wind Run adds your active time, distance and finish date and time. The apps use the step ID to open the right screen. PowerJack doesn't receive your full run log, GPS route, heart rate readings, weight or Apple Health records through this feature.\n\nThe apps can also sync these step entries through a separate private area of your iCloud account that both apps can access. On iPhone, Wind Run's iCloud Sync is off by default. PowerJack's separate iCloud Backup setting is on by default. Either app can sync entries even if the other app's setting is off.\n\nOnce your iPhone has sent the PowerJack run list to your watch, the watch can still read shared entries in iCloud and send results for steps it knows about from iCloud, even after you turn off both settings on your iPhone.\n\nPowerJack removes a completed entry from the shared folder after copying the time and distance into its workout. The result and the name and ID of any workout you picked can stay in PowerJack's workout. When Wind Run refreshes the list, it removes waiting entries more than seven days old and any entries completed or skipped more than seven days ago."
            ),
            Section(
                heading: "Maps",
                body: "Route maps are drawn with Apple Maps. To show a map, your device downloads map images for that area from Apple, under Apple's Privacy Policy. Your route line is drawn on your device and is not sent to Apple Maps. To show the town a workout started in, and to search by place, Wind Run works out the parks, neighborhoods, towns and states a US workout went through on this iPhone, from map data that comes with the app. Points within 250 m of the start and end are skipped, so your home is never one of them. For a workout that started outside the US, Wind Run asks Apple Maps once for the town at a random point 50 to 150 m from the start, never the start itself. The places are kept only on this iPhone, and are left out of iCloud, backups and exports. To find your fastest stretches and runs that went the same way, search also keeps each run's best times and a local route index with 150 m cells, 1 km blocks and nearby borders, plus the start, end, center between them, and halfway point by distance. These are kept only on this iPhone too, and are left out of iCloud, backups and exports. Each run keeps the time zone it started in, such as America/Los_Angeles, so its start time stays right after you travel. The time zone goes wherever the run goes, through iCloud Sync and Save workouts to Health, and is left out of exports."
            ),
            Section(
                heading: "Weather",
                body: "Weather for Runs, under Settings → Your Data, is off until you turn it on. With it on, after a run Wind Run asks Apple Weather once for that run's temperature, sky, wind and humidity. It sends only the middle of a square about 5 km across that the run started in, and the time of the run, never your route or where the run started. Apple Weather handles the request under Apple's Privacy Policy. The weather is kept with the run, and goes to iCloud with it if iCloud Sync is on."
            ),
            Section(
                heading: "Voice, Haptics and Live Activities",
                body: "Voice call-outs are spoken on your device from voice clips built into the app, or by the system voice. Haptics are played on your device. The Live Activity on your Lock Screen and in the Dynamic Island is updated by the app on your iPhone, with no push server."
            ),
            Section(
                heading: "Exports and Trace Logs",
                body: "Export Runs saves files only when you ask, and leaves out locations, dates, times, heart rate, names, weight and device names. GPS readings near where each run starts and finishes, 250 m unless you change it, are left out too. Under Settings → Your Data → Starting Point you can pick another distance, or pin places on a map to hide instead, such as home. Pins are kept with your settings and never go in an export. A run's weather goes in the export rounded, without its place or time. Trace logging, under Developer Tool, is off unless you turn it on. Its files stay on your iPhone and leave out places, clock times, typed words, names, heart rate and weight. Neither ever leaves your iPhone unless you share it yourself."
            ),
            Section(
                heading: "Third Parties",
                body: "Wind Run includes two open-source libraries, ZIPFoundation and Garmin's FIT SDK, to read Strava exports. They run only on your device and send nothing anywhere. Wind Run contains no other third-party code or SDKs. It uses Apple services and exchanges data with PowerJack as described above. The offline map data comes from Overture Maps and OpenStreetMap contributors and is part of the app, so nothing is sent to them. Settings → Legal → Offline Map Data lists its credits."
            ),
            Section(
                heading: "Deleting Your Data",
                body: "You can delete a run in Wind Run. With iCloud Sync on, Wind Run also removes that run from its private iCloud database when it syncs. If Wind Run saved it to Apple Health and still has permission, you can also delete the Apple Health copy or keep it. Deleting the run on your iPhone doesn't remove the watch's local copy or undo a completed step in PowerJack. PowerJack can still read a result Wind Run already shared, even if it hasn't copied that result into the workout yet.\n\nTurning off iCloud Sync lets you delete or keep Wind Run's iCloud copy. This choice doesn't erase the separate PowerJack entries in iCloud. Deleting Wind Run removes its local app data on that device. Copies on other devices, in Apple Health, in iCloud or in the folder PowerJack can still access may remain."
            ),
            Section(
                heading: "Age and Children",
                body: "Wind Run is intended only for adults 18 and older. Where Apple says an age law applies to you, Wind Run asks Apple on iPhone, through Declared Age Range, whether you are 18 or older. Apple works out whether a law applies from where you are and your Apple Account; Wind Run only learns the yes or no, never where you are. Apple shows its own sheet, and you choose whether to share. Wind Run only learns whether you are 18 or older, never your birthday or exact age, and keeps only that you passed, or that no check was needed, on your iPhone and your paired Apple Watch. The age check never keeps an age. Its answer is never sent to the developer, to iCloud or to anyone else, and it isn't written to trace logs. If Apple says you are under 18, Wind Run can't be used, and where a law applies it can't be used until you share your age range. Where no law applies, or Apple can't say, Wind Run doesn't ask, and it checks again each time it opens. Once you pass, you aren't asked again on that iPhone."
            ),
            Section(
                heading: "Public Source Code",
                body: "Wind Run's source code is public, so anyone can check this policy against the code at https://github.com/it-is-i-lobster-tail/wind-run."
            ),
            Section(
                heading: "Changes and Contact",
                body: "If this policy changes, the new version will be posted with a new date. Questions can be raised as an issue on the Wind Run GitHub repository."
            ),
        ]
    )

    static let termsAndConditions = LegalDocument(
        title: "Terms and Conditions",
        lastUpdated: "December 1, 2026",
        sections: [
            Section(
                heading: "Agreement",
                body: "By using Wind Run you agree to these terms and to the Privacy Policy. If you do not agree, do not use the app."
            ),
            Section(
                heading: "Adults Only",
                body: "Wind Run is only for people 18 and older. By using it, you confirm that you are at least 18. Where Apple says an age law applies to you, Wind Run checks this with Apple's Declared Age Range on iPhone, and can't be used by anyone Apple says is under 18 or by anyone who chooses not to share their age range."
            ),
            Section(
                heading: "Not Medical Advice",
                body: "Wind Run is a running log and training planner, not a doctor, coach or physical therapist, and not a medical device. Nothing in the app is medical, health or professional fitness advice, and it does not diagnose, treat or prevent any condition. Heart rate and other readings are not for medical use."
            ),
            Section(
                heading: "See a Medical Provider First",
                body: "Talk to a doctor or other qualified medical provider before starting any running or training plan, and before changing one. This matters most if you are pregnant, injured, recovering from surgery, taking medication, or have any heart, blood pressure, breathing, joint or other health condition."
            ),
            Section(
                heading: "Run at Your Own Risk",
                body: "Running, and especially speed work, long runs and racing, carries a real risk of injury, illness and death. You choose where, when, how far and how hard you run, and you voluntarily accept every risk of running, whether or not you follow anything shown in the app."
            ),
            Section(
                heading: "Stop if Something Is Wrong",
                body: "Stop running right away if you feel pain, chest pain or pressure, shortness of breath, dizziness, faintness, nausea, numbness, or anything else that feels wrong. Get medical help if it does not pass quickly. Do not run through pain."
            ),
            Section(
                heading: "Run Safely",
                body: "Obey traffic laws and stay aware of traffic, cyclists and other people. Keep your eyes on your route, not on your iPhone or watch, especially when crossing roads. Keep audio low enough to hear what is around you. Be seen in the dark, dress for the weather, take care in heat and cold, and drink enough water. Let someone know your route when running alone."
            ),
            Section(
                heading: "Measurements Are Estimates",
                body: "Distance, pace, time, heart rate, steps, climb, calories and other numbers come from GPS and sensors that can be wrong, sometimes by a lot. Do not rely on them for safety, medical or competitive decisions."
            ),
            Section(
                heading: "The Coach",
                body: "Coach plans are general and built only from what you tell the app and from your runs. The coach does not know your health, and its plans may not suit you. You decide whether to run each workout, and you can ease off, skip or stop at any time. Reporting an injury in the app only changes your plan. It is not a substitute for medical care."
            ),
            Section(
                heading: "Race Comparisons",
                body: "When the coach compares a race time with other runners, it uses published race statistics: Compare Running Finish Times and The State of US Marathons 2025 from RunRepeat, and What's a Good 5K Time? by Brian Rock in Outside (2025). Those figures belong to their authors, and Wind Run is not affiliated with or endorsed by them. Settings › FAQ links to each source. Comparisons are rough estimates for motivation, not rankings or official results."
            ),
            Section(
                heading: "No Guarantees",
                body: "Plans, workouts, call-outs and other suggestions in Wind Run are general and may not suit you. Results are not guaranteed. Use your own judgment and adjust or skip anything that is not right for you."
            ),
            Section(
                heading: "Provided As Is",
                body: "Wind Run is provided free and \"as is\", without warranties of any kind, express or implied, including fitness for a particular purpose. The app may contain errors, and your data may be lost. Keep your own records of anything important."
            ),
            Section(
                heading: "Limitation of Liability",
                body: "To the fullest extent allowed by law, the developer and contributors are not liable for any injury, illness, death, loss of data, or any direct, indirect, incidental or consequential damages arising from your use of Wind Run or from any running or exercise you do. You release them from all such claims."
            ),
            Section(
                heading: "Apple",
                body: "These terms are between you and the developer, not Apple. Apple is not responsible for Wind Run or its content, and has no duty to provide maintenance or support for it."
            ),
            Section(
                heading: "Changes",
                body: "These terms may change. Using Wind Run after a change means you accept the new terms. If any part of these terms cannot be enforced, the rest still applies."
            ),
        ]
    )
}
