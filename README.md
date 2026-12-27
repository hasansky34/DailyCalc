# Daily Calc

A spending app for iPhone with a Lock Screen widget. It needs a Mac with Xcode 27 (Xcode 26 also works) and an iPhone with iOS 26 or newer. The round **+** button uses a new style on iOS 27 and looks the same on iOS 26.

## Put it on your iPhone

1. Open `DailyCalc.xcodeproj` in Xcode.
2. Click the blue **DailyCalc** icon at the top of the file list, then open **Signing & Capabilities**.
3. Under Targets, select **DailyCalc** and choose your team. Do the same for **DailyCalcWidget**.
4. Connect your iPhone and choose it at the top of the window. If Xcode asks, turn on Developer Mode on the iPhone.
5. Press the Run button.

If Xcode says the identifier isn't available, change the one line in `Config/Signing.xcconfig`.

## Install with appdb

Every push builds the app on GitHub and publishes an unsigned file, which appdb signs for your device:

`https://github.com/hasansky34/DailyCalc/releases/download/latest/DailyCalc.ipa`

Sign it with your own developer account and App Groups turned on. Without an App Group the app works, but the Lock Screen widget can't read your numbers. To build the file on a Mac, run `bash make_ipa.sh`.

## Set it up on your iPhone

1. Open Daily Calc, enter your monthly limit and allow notifications. Amounts are in euros unless you pick another currency.
2. Follow the Apple Pay steps that the app shows. You can find them again in Settings.
3. Hold your Lock Screen, tap **Customize**, choose the Lock Screen, tap the area below the clock and add **Daily Calc**.

## The rules it follows

- **The daily limit** is worked out each morning: what's left of the month divided by the days left, today included.
- **Left today** is that limit minus what counts today. Spending less or more than the limit raises or lowers all the days after it.
- **A split purchase** is divided into equal parts, starting on the day you bought it. Cents that don't divide go to the first days. Each part counts in the month it falls in.
- **Extra money** waits in its own pot and passes from month to month. When a day goes over, the pot pays the difference. What it pays still counts in the month.
- **At the end of the month**, what's left becomes extra money and the new month starts at the full amount.
- **Goals** are filled from History: open a finished day and save what was left. That money leaves the month.
- **The month alert** comes once, when 70% of the monthly limit is spent.
- **A new monthly limit** starts on the day you change it.

## What the screens show

- **Today:** a slim outer ring for the month, a wide inner ring for today, what's left today and tomorrow in numbers, and a graph of the last 7 days. The background turns warm when you go over.
- **History:** one bar for every day of the month. Swipe for earlier months and tap a day to open it.
- **Goals:** a card with a ring for each thing you save for.

## Where things are

- `Shared`: the money rules and the saved file, used by the app and the widget
- `DailyCalc`: the app, its notifications and the Log Purchase action for Shortcuts
- `DailyCalcWidget`: the Lock Screen widget
- `Config`: signing and app settings
