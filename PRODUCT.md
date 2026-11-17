# Tactical HR — product canon

> Status: **v0.1 (2026-11-14)**, written after the first accepted iteration. Ivan edits it when the
> scope changes. Other files link here; they do not restate it.

## 1. What it is

A watch face for Ivan's Garmin Instinct 2X Solar (Tactical). It looks and behaves like the stock
face he uses every day, with the things he wants changed: the heart rate and the step count as
numbers in the bottom row, and the air-raid alert state in the top-left corner.

One user, one watch. It is not published to the Connect IQ store.

## 2. What is on the screen

| Area | Content |
|---|---|
| top left | air-raid alert element, Ivan's artwork: a radar whose sector shows the level (empty / hatched = yellow / solid = red) plus a symbol: cross (no data), tick (no alert), "!" (alert, threat not known), or a threat silhouette; at red level the symbol sits on a lit badge |
| round window | weather icon and temperature |
| left column | hours, minutes (outlined, half-tone), in a bracket frame |
| flag box | seconds while the watch is awake and for a short while after |
| bar | 24 hours centred on now: daylight solid, night half-tone |
| under the bar | time of the next sunrise or sunset, then weekday and day |
| bottom | heart icon and **heart rate number**, steps icon and steps today |

## 3. Principles

1. **The stock face is the reference.** Positions, sizes, line weights, fonts and icons match it
   pixel for pixel wherever the platform allows. A deliberate difference is written down in §4.
2. **Measure, don't eyeball.** Geometry comes from tracing a photo of the real screen
   (`tools/trace/lcd_grid.py`) and from pixel measurements of the simulator render.
3. **The watch must stay fast and frugal.** A face that makes the buttons lag is broken, however
   good it looks. Work that changes once a minute is done once a minute.
4. **Honest data.** A value the watch cannot know is shown as dashes, never as a stale or made-up number.
5. **The simulator is not the watch.** A change is finished when Ivan has seen it on his wrist.

## 4. Deliberate differences from the stock face

- The bottom row holds the heart rate and the steps as numbers in a 14 px version of the digit face.
  The stock face has a heart rate graph there and the steps at the top.
- The top-left corner shows the alert state instead of the steps. An answer older than 12 minutes,
  or none, is shown as "unknown".
- Two slots can be set in the face's own menu on the watch (Customize in the face list): the round
  window and the top block above the hours frame each show either the weather or the alert. By
  default they are as above, weather in the window and the alert on top. The alert in the window is
  one picture from Ivan's round set, a ring with the level's sector and the threat's silhouette. The
  weather on top is the window's icon lit on black with the temperature in the font of the seconds
  and the sun time (18 px digits) on the icon's bottom row, centred by their ink in the visible span.
- The half-tone of the minute digits and of the night part of the bar is lighter than stock
  (one lit pixel in three instead of one in two), at Ivan's request.
- The time column (brackets, digits, hairline, heart) is centred on one vertical axis; on the stock
  face the bottom brackets sit 1 px to the right of the top ones.
- In the round window the weather icon is larger than stock (30 x 22 instead of 18 x 14) and the
  temperature is in the font of the seconds (18 px digits instead of the stock 23 px), at Ivan's
  request. Each icon is shifted sideways so that its lit pixels balance on the window's centre line.
- Weather states that were never photographed on the stock face (everything except "partly cloudy,
  night") and the sunset icon are drawn in the stock style, not copied.

## 5. Boundaries

- No secrets, tokens or the developer key in the repo.
- No personal data in the repo: Ivan's photos stay in `incoming/` (ignored), locations are not written down.
- Nothing here changes Rancho or any other host. Services are planned and landed from `chuck-norris`.
