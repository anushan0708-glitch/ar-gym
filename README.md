# AR Gym

A personal iPhone app for training and food, built with AI (Claude Code) over a few days.
The whole app is here: use it, change it, or read it to see how such an app is put together.

The app itself is in Danish.

![AR Gym demo](media/ar-gym-demo.gif)

| Today | Workout | Lock screen | Meal plan | Progress |
|---|---|---|---|---|
| ![](media/01-i-dag.png) | ![](media/02-traening.png) | ![](media/03-laaseskaerm.png) | ![](media/04-madplan.png) | ![](media/05-fremgang.png) |

## What it does

- **Today:** calories left, protein, carbs and fat against a target worked out from your own measurements.
- **Workouts:** a strength programme with a rest timer. The timer also shows on the lock screen. The app suggests the next weight from what you logged last time.
- **Food:** a weekly meal plan with recipes scaled to your calorie target, a shopping list, barcode scanning, Danish fast food chains, and your own units (slice, piece, glass).
- **Photo of your meal:** take a picture and get a rough estimate. This part needs your own Claude API key (see below).
- **Progress:** weight, body fat and waist over time, and progress photos behind Face ID.
- **Apple Health:** reads steps, activity and sleep if you allow it.
- **Light and dark:** follows the phone's appearance setting.

Everything is stored on the phone. There is no account and no server.

## Put it on your own iPhone

You need a Mac with Xcode, an iPhone with iOS 18 or later, and an Apple ID. A free Apple ID is enough.

1. Install [Xcode](https://apps.apple.com/app/xcode/id497799835) from the App Store and open it once.
2. Install XcodeGen, which creates the Xcode project file:
   ```bash
   brew install xcodegen
   ```
3. Get the code and create the project:
   ```bash
   git clone https://github.com/anushan0708-glitch/ar-gym.git
   cd ar-gym
   xcodegen generate
   open ARGym.xcodeproj
   ```
4. In Xcode, select the **ARGym** target, open **Signing & Capabilities**, and pick your own team (your Apple ID). Do the same for **ARGymWidgets**. Change the bundle identifier `com.example.argym` to something of your own, for example `com.yourname.argym`, in both targets (the widget's must start with the app's).
5. Connect your iPhone with a cable, choose it at the top of Xcode, and press **Run**.
6. The first time, the phone asks you to trust the developer: Settings → General → VPN & Device Management.

Good to know:

- With a free Apple ID the app stops opening after 7 days. Press Run in Xcode again and it works for another 7. Your data stays on the phone. A paid Apple Developer account makes that a year.
- To try it without a phone, pick an iPhone simulator in Xcode and press Run. Add the launch argument `-demo` to start with sample data.
- I have only installed it with a paid developer account. If a free account refuses the Apple Health part, remove the HealthKit capability in Xcode; the rest of the app works without it.

## Photo of your meal (optional)

This feature sends the photo to the Claude API and gets an estimate back. It needs an API key from [platform.claude.com](https://platform.claude.com), which is billed separately from a Claude subscription. You type the key into the app, and it is stored in the iPhone's Keychain only. Leave it out and the rest of the app works the same.

## Make it yours

Most of the content is plain text files in `Packages/FormKit/Sources/FormKit/Resources/`: exercises, workout programmes, recipes, ingredients and foods. Change those and the app changes with them. The starting profile is `Profile.standard` in `Models.swift`.

Run the tests with:

```bash
cd Packages/FormKit && swift test
```

## Please note

Calories, targets and suggested weights are estimates, not medical or dietary advice. Fast food figures come from the chains' own published numbers for Denmark (see `docs/fastfood-sources.md`) and can be out of date.

## Dansk

AR Gym er en iPhone-app til træning og mad, som jeg har bygget med AI (Claude Code) på et par dage. Koden ligger frit her. Du må bruge den, ændre den eller bare læse den for at se, hvordan sådan en app er sat sammen. Følg trinene ovenfor for at få den på din egen telefon: du skal bruge en Mac med Xcode, og med en gratis Apple-konto skal du trykke Run igen hver 7. dag.

## License

MIT. See [LICENSE](LICENSE).
