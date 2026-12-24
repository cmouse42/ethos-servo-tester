# Servo Tester for FrSky ETHOS

A full-screen dashboard that moves servos from one end of their travel to the
other, at a speed and for a time you choose. It can test up to 16 channels at once.

![Servo Tester dashboard running a test on six channels](images/dashboard-running.png)

*Dashboard images are rendered from the script. Fonts may look slightly different on your radio.*

**Download:** get the `.zip` file from the [latest release](https://github.com/cmouse42/ethos-servo-tester/releases/latest).

**Free to use, change and share.** This script is in the public domain. See
[Licence](#licence) below.

**Tip: make a separate model just for servo testing.** Keep it on the radio and switch
to it whenever you want to test a servo. Your flying models stay untouched, no stick
or throttle mixes get in the way, and the setup only has to be done once. A model
picture is included so it's easy to spot in the model list.

**You need**

- A FrSky touchscreen radio running ETHOS 1.6 or later. It was written for the
  X20RS, and tested on an X20RS radio and in the simulator on ETHOS 26.2.0.
- A receiver, the servos, and a power supply that can run all the servos together.

Menu names below may differ slightly between ETHOS versions.

## Safety first

- **Remove propellers and disconnect motors.** The script moves any channel you
  select, including one with a speed controller on it.
- **Use a separate, blank model**, as described below. Don't add this to a model you fly.
- **If the servos are fitted in an aircraft, turn Travel down first,** unless this model
  already has safe limits in Model / Outputs. See [First test](#7-first-test).

## 1. Install the script on the radio

Use **one** of the two methods below. If an older copy of this script is already on
the radio in a folder with another name, delete that folder first. Two copies would
clash.

### Method A: FrSky Suite (easiest)

1. Connect the radio to the computer and open FrSky Suite.
2. Open the **Lua Library** and choose to install from a local `.zip` file.
3. Select the Servo Tester `.zip` file you downloaded. Don't unzip it first.
4. Install it, then restart the radio.

### Method B: copy it to the SD card

1. Unzip the Servo Tester `.zip` file on your computer.
2. Open the radio's SD card on your computer. Either connect the radio by USB and
   choose the option that gives access to its storage, or switch the radio off and
   put the SD card in a card reader.
3. Open the `scripts` folder on the card. If there isn't one, create it.
4. Copy the whole `Servo-tester` folder into it. The `.json` file isn't needed for
   this method. The result must be:

   ```
   scripts/Servo-tester/main.lua
   ```

5. Eject the card or disconnect USB safely, then restart the radio.

ETHOS finds the script when it starts. There is nothing to run.

## 2. Create a separate model for servo testing

1. Open **Model select** and create a new model.
2. ETHOS offers several model types, such as plane, helicopter and drone. Choose the last
   one, **Other**. Unlike the rest, it doesn't add any standard mixes, so you start with a
   clean slate.
3. Name it something like `Servo Test`.
4. Open **Model / Mixes** and check that the list is empty. If you chose another type,
   delete every mix listed.

Mixes left behind, such as Ailerons or Throttle, would let the sticks move the
servos during a test.

## 3. Bind the receiver

1. Open **Model / RF System** and turn on the RF module you use.
2. Choose the protocol that matches your receiver.
3. Set the **channel range** to cover every channel you will test. For example,
   use CH1 to CH8 for eight servos.
4. Register the receiver, if your protocol requires it, then bind it. Follow the
   receiver's own instructions.
5. Check that the radio shows a connection to the receiver.

Leave the servos unplugged for now.

## 4. Turn on the channels to test

1. Open **Model / Lua**.
2. Turn on one entry for each channel you need: `Servo Tester CH1`, `Servo Tester CH2` and so on.

For four servos, turn on `Servo Tester CH1` to `Servo Tester CH4`. Only the channels you turn on
here appear on the dashboard.

This page is shared by every installed script that provides sources or tasks, so you may
see entries from other scripts too. Leave those as they are. These switches apply only to
the current model.

## 5. Add one mix per channel

**Don't skip this step.** Without the mixes the dashboard looks as if it is working,
but no servo moves.

1. Open **Model / Mixes** and add a **Free mix**.
2. Leave **Active condition** on *Always on*.
3. Tap **Source**. In the Category list, scroll right down to **Lua**, which is
   below *Special* and easy to miss. Choose `Servo Tester CH1`.
4. Leave the weight at 100%.
5. Leave **Outputs count** at 1 and set the output to **CH1**.
6. Repeat for each channel, always matching the numbers:

| Mix source | Output |
|---|---|
| Servo Tester CH1 | CH1 |
| Servo Tester CH2 | CH2 |
| Servo Tester CH3 | CH3 |
| Servo Tester CH4 | CH4 |

## 6. Add the dashboard and model picture

Make sure the servo test model is the one in use.

**Add the dashboard**

1. From the home screen, tap the **Multiple Screens icon** in the middle of the bottom
   bar. This opens **Configure screens**.
2. Add a screen and choose the **full-screen layout with a single widget**.
3. Tap the empty widget area, choose **Change widget** and select **Servo Tester**.

**Add the model picture (optional).** Do this now, while you are still in Configure
screens. A picture called **ServoTest** comes with the script.

4. Tap the Servo Tester widget you just added. If a menu appears, choose **Configure
   widget**. This opens its settings page.
5. At the top, turn on **Servo Tester model picture**. It copies the picture to the
   radio's `bitmaps/models` folder and applies it to this model, replacing any picture the
   model already has.
6. A message tells you whether it worked. If the switch is already on, this model is
   already using the picture.

**Go to the dashboard**

7. **Leave Configure screens completely**, back to the normal home screen, then swipe to
   the new screen. While you are still in Configure screens, tapping the dashboard opens
   its settings instead of working the buttons.

You should see one tile for each channel you turned on in step 4.

**To come back to the settings page later,** swipe from the dashboard to a normal home
screen, tap the **Multiple Screens icon**, go to the Servo Tester screen and tap the
widget. [The settings page](#the-settings-page) has more detail. To use a different
picture, choose it in **Model / Edit model**.

### If the picture was not installed

You can copy it by hand instead:

1. Connect the radio to the computer so that you can see its storage, or put the SD
   card in a card reader. On the radio itself, you can use **System / File Manager**.
2. Copy `ServoTest.bmp` from `scripts/Servo-tester` to `bitmaps/models`. If there is no
   `models` folder inside `bitmaps`, create it. Don't rename the file to anything longer
   than 11 characters plus `.bmp`, or ETHOS won't list it.
3. Restart the radio if you disconnected it or removed the card.
4. With the servo test model in use, open **Model / Edit model** and choose
   **ServoTest** as the picture.

The picture is 300 x 280 pixels, the size used by X20 radios.

## 7. First test

**Choose the Travel setting first**

- **Servo on the bench, not fitted to anything:** 100% Travel is fine. Hold or clamp the
  servo, and keep the arm clear of wires and fingers.
- **Servo fitted in an aircraft or other installation:** turn **Travel** down before you
  start, for example to 30%, and increase it in small steps while you watch the linkage.
  Full travel can jam a linkage or control surface and damage the servo.
- **Exception:** you can use 100% in an installation if you have already set safe **Min**
  and **Max** limits for that channel in **Model / Outputs**, in the model you are running
  the test from. 100% Travel then goes only as far as those limits.

**Limits belong to one model.** Those you set in your flying model do not apply in the
servo test model. Enter them there too, or keep Travel low.

If a servo buzzes or strains at either end, tap **STOP** and lower Travel.

**Run the test**

1. With no servos connected, tap **CH1**, then **START**, then **CONFIRM**. The bar
   should sweep both ways and the microsecond value should change with it.
2. Tap **STOP** and check that the bar returns to the centre.
3. Switch off the receiver's power, then plug each servo into its receiver channel.
4. Power up and test one servo first, with **Sweep time** at 3 to 4 seconds. Speed it up
   once the servo moves freely.

## Using the dashboard

| Control | What it does |
|---|---|
| Channel tiles | Tap to select or deselect. Locked while a test is running. |
| All / None | Selects or clears every channel. |
| Sweep time | Time from one extreme to the other, 0.2 to 20 seconds. |
| Run time | Length of the test, 10 seconds to 60 minutes. |
| Travel | How far the servos move, 10 to 100% of the channel's limits in Model / Outputs. |
| START | Tap, then tap **CONFIRM** within 3 seconds. |
| STOP | Ends the test and returns the servos to centre. |

**Warnings** appear in a red bar at the top:

| Warning | Meaning |
|---|---|
| `RF MODULE IS OFF` | No RF module is turned on in this model. |
| `NO RECEIVER` | The radio isn't getting telemetry from a receiver. |
| `RECEIVER LOST` | The receiver stopped answering during a test, so the test was stopped. Often a power problem. |
| `CH2: check its Free mix` | That channel had no output. |

![Dashboard warning that channel 3 has no output](images/dashboard-warning.png)

You can still start a test without a receiver by tapping again, because receivers with no
telemetry, or with it turned off, also show `NO RECEIVER`.

The test also stops if you press RTN or leave the dashboard screen, including by
swiping to another screen. Your settings
are saved with the model. A test never starts by itself.

## The settings page

The widget has its own settings page. You need it to add the model picture. It also has
the dashboard's other settings, which you can change in either place.

**To open it from the dashboard**

1. Stop any test that is running.
2. Swipe, or press the PAGE key, to go to a normal home screen. The dashboard fills the
   whole display, so it has no bottom bar of its own.
3. Tap the **Multiple Screens icon** in the middle of the bottom bar to open
   **Configure screens**.
4. Go to the screen that holds the Servo Tester.
5. Tap the Servo Tester widget. If a menu appears, choose **Configure widget**. Don't
   choose *Change widget*, which replaces the dashboard with something else.

| Setting | What it does |
|---|---|
| Servo Tester model picture | Adds the supplied picture to the current model. On means the model is using it. |
| Sweep time, Run time, Travel | The same settings as on the dashboard. |
| Test CH1, Test CH2 ... | Selects channels for the test, like tapping their tiles. |

**To get back,** leave Configure screens completely, then swipe to the dashboard.

**Not to be confused with Model / Lua.** That page decides which channels are available in
this model (step 4). The settings page chooses which of those to test.

## Troubleshooting

| Problem | Fix |
|---|---|
| Servo Tester isn't in the widget list | Check the path is `scripts/Servo-tester/main.lua`, then restart the radio. |
| "No test channels available in this model" | Turn on the channels in **Model / Lua** (step 4). |
| No Lua category in the mix source list | Scroll below *Special*. If it isn't there, do step 4 first. |
| A tile turns red and shows `NO OUTPUT` | Its Free mix is missing or set to the wrong output (step 5). |
| Can't find the model picture switch | It is on the widget's [settings page](#the-settings-page), not in Model / Lua. |
| ServoTest isn't in the list of model pictures | Check it is in `bitmaps/models`, then restart the radio (step 6). |
| The first tap does nothing | It only gives the dashboard focus. Tap again. |
| Tapping opens the widget's settings page | You are still in Configure screens. Go back to the normal home screen. |
| The sticks move the servo but the test doesn't | The channel still has a stick mix and has no servo tester mix. Delete the stick mix and add the Free mix (step 5). |
| Tiles move but the servo doesn't | Check the receiver connection, servo power, the plug position and the channel range (step 3). |
| The servo doesn't reach its end points | Increase **Sweep time**. The servo may not be able to move that fast. |
| The receiver cuts out with several servos | The power supply is too weak. Test fewer servos or use a stronger supply. |

## Licence

This is free software, released into the **public domain** under
[The Unlicense](https://unlicense.org). It costs nothing, and you may use, copy,
change, share or even sell it, for any purpose, without asking or giving credit.
The full text is in `LICENSE.txt`. This includes the model picture.

**No warranty.** The script is provided "as is" and you use it at your own risk. The
authors are not liable for any damage or injury, including damage to servos,
linkages, models or radio equipment. Please follow the safety notes at the top.

This is an independent project. It is not made, endorsed or supported by FrSky.
FrSky and ETHOS are names belonging to their owner, used here only to say what the
script works with.
