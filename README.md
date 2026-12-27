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

1. Open Daily Calc, enter your limits and allow notifications. Amounts are in euros unless you pick another currency.
2. Follow the Apple Pay steps that the app shows. You can find them again in Settings.
3. Hold your Lock Screen, tap **Customize**, choose the Lock Screen, tap the area below the clock and add **Daily Calc**.

## The rules it follows

- **Left today** is today's limit, plus or minus what carried over, minus what counts today.
- **A split purchase** is divided into equal parts, starting on the day you bought it. Cents that don't divide go to the first days.
- **Leftover money** is added to the next day, unless you spread it or put it into a goal.
- **Extra money** waits in its own pot and passes from month to month. When a day goes over, the pot pays the difference, and the day only goes into minus once the pot is empty.
- **The month** counts each part of a split purchase in the month it falls in, including parts still to come.
- **The pace warning** comes when at least a quarter of the monthly limit is spent and that is 10 points ahead of the calendar. It comes at most once a week.
- **Goal money** was left over from earlier days, so spending it doesn't count towards the daily or monthly limit.
- **New limits** start on the day you change them.

## Where things are

- `Shared`: the money rules and the saved file, used by the app and the widget
- `DailyCalc`: the app, its notifications and the Log Purchase action for Shortcuts
- `DailyCalcWidget`: the Lock Screen widget
- `Config`: signing and app settings
