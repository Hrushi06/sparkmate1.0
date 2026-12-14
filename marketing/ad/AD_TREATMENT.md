# Sparkmate: 9-second launch ad

**Deliverables** (both 1080×1920, 9:16, 30 fps, H.264 + AAC stereo):
- `sparkmate_ad_11s_slow.mp4`: **main cut.** 20% slower (0.8× speed), 11.25 s, music at 96 BPM
- `sparkmate_ad_9s.mp4`: original fast cut, 9.0 s, music at 120 BPM. Use it where shorter is better, such as Stories ads

The shot list below gives times for the 9 s cut. For the slow cut, multiply each time by 1.25.
**Placements:** Instagram Reels, Stories, Reels ads (also works for YouTube Shorts)
**Cover image:** `sparkmate_ad_cover.png` (the end card)

## The idea
**"From dull to spark."** Most people already find dating apps tiring: endless swiping, dead chats. The ad opens on that feeling in a cold, grey world. The cupid arrow then cuts through the screen, and everything after it is warm coral. In this ad the brand colour is literally the spark.

Why it works on Instagram:
- **Hook inside 1 second.** The word "Swipe." hits three times in sync with the beat, then "Still nothing?" lands on a pain point the viewer already has.
- **Pattern break at 1.3 s.** The arrow wipe changes the whole colour world, which stops the thumb.
- **Product truth.** It shows the real app UI (the editorial monochrome design), not abstract graphics.
- **Breaking the frame.** The "Verified profile" chip, the 92% match ring and "You both love chai" pop outside the phone's edges, which reads as premium.
- **Emotional payoff.** The match moment ends in a real conversation, showing the AI icebreaker.
- **One continuous hero element.** The match heart becomes the logo heart, and the arrow strikes it just like the app's own launch animation.
- **Works with sound off.** Every beat has on-screen text, and all key text stays inside Reels safe zones (clear of the top 250 px, bottom 340 px and right-hand buttons).

## Shot list

| Time | Scene | On screen | Sound |
|---|---|---|---|
| 0.0–1.3 | **Hook** | Dark, grey profile cards flick away. "Swipe. Swipe. Swipe." slams in, then "Still nothing?" | Low drone, three punchy hits with card swooshes, a hollow "dun" |
| 1.3–1.7 | **The spark** | A glowing cupid arrow streaks diagonally. Coral bursts open along its path | Arrow "thwip" into a sub-boom; the music starts |
| 1.7–4.5 | **Product** | Phone rises in 3D. "Real people." → "Real chemistry." Verified chip, match ring counting to 92%, "You both love chai". A finger taps Like, the LIKE stamp lands, the card swipes right | Pops and ticks synced to each callout; tap; swipe whoosh |
| 4.5–6.7 | **It's a Spark** | Zoom through the screen into the match moment. Two portraits collide, the heart bursts. "It's a Spark!", then an AI icebreaker is sent and Ananya replies | Riser into a boom plus bell chime; send and receive sounds |
| 6.7–9.0 | **End card** | Coral iris expands from the heart, the arrow flies in and strikes it. "Sparkmate", "Find your spark.", "COMING SOON ON PLAY STORE", "Follow for early access 🔔" | Arrow strike plus final chord and shimmer |

## Caption for posting
```
Swiping forever? Time to find your spark ✨🏹

Sparkmate is a new dating app built for real connections:
✅ Verified profiles. No fakes.
💘 Compatibility scores that actually mean something
💬 AI icebreakers, so you never start with "hey"

📲 Coming soon on Play Store. Follow for early access 🔔

#Sparkmate #DatingApp #ComingSoon #DatingInIndia #FindYourMatch #NewApp #LaunchingSoon
```

## Posting tips
- **Reels:** upload the MP4 as is and choose `sparkmate_ad_cover.png` as the cover.
- **Audio:** the video includes custom sound design. To ride a trending sound instead, turn the original audio down to about 20% in the Instagram editor and add the trending track. The visual hits are timed to 96 BPM in the slow cut and 120 BPM in the fast cut, so most pop tracks will line up.
- **As a paid ad (Meta Ads Manager):**
  - Objective: Awareness (or Leads, with a waitlist form).
  - Audience: ages 21–32 in your launch cities.
  - Run the 9 s version on Reels and Stories placements.
  - Button: "Learn more" or "Sign up".
- **Stories version:** post the same file, then add a link sticker pointing to your waitlist on the end card.

## Upgrading to real people (live-action version)
The current portraits are illustrations. They are clearly not real users, which keeps the ad honest before launch. For a more realistic version, there are two options.

### Option A: swap in real photos (no editing needed)
Photograph models or friends **who have signed a consent / model release**. Save the photos as:
```
marketing/ad/photos/ananya.jpg   marketing/ad/photos/arjun.jpg
marketing/ad/photos/meera.jpg    marketing/ad/photos/kabir.jpg
```
Use portrait orientation, face in the upper third, and warm natural light. Then re-render with the commands at the end of this file. The photos replace the illustrations automatically.
Don't use stock photos or photos from the internet. Showing a real person as a dating-app user without their consent is a legal and trust risk.

### Option B: shoot a live-action version of the same script
Shot list for a phone or small-crew shoot:

| Time | Shot |
|---|---|
| 0–1.3 s | Close-up of a bored face lit only by a phone screen at night, thumb swiping fast. Desaturated, cool colour grade |
| 1.3–1.7 s | Match cut: a flash of warm light across the face (practical light or a coral gel) |
| 1.7–4.5 s | Over-the-shoulder shot of the Sparkmate screen (screen-record the real app), then a small smile as they tap Like |
| 4.5–6.7 s | Phone buzzes, a genuine laugh at the reply. Cut to two cups of chai clinking at a café |
| 6.7–9 s | Reuse the animated end card from this ad, so the brand look stays consistent |

Grade the opening cold and desaturated, then warm (coral highlights) after the spark. Cast real-looking people, not polished models. Authenticity is the brand promise.

## Re-rendering
Requirements: Google Chrome, Node 20+ and the macOS command-line tools (no other dependencies).
```bash
cd marketing/ad
swiftc -O -sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk encode.swift -o /tmp/encode

# slow cut (0.8× speed, 11.25 s)
node --experimental-websocket render.mjs "ad.html?speed=0.8" /tmp/sparkmate_frames_slow 30 11.25
node audio.mjs sparkmate_ad_audio_slow.wav 1.25
/tmp/encode /tmp/sparkmate_frames_slow 30 sparkmate_ad_audio_slow.wav sparkmate_ad_11s_slow.mp4

# fast cut (9 s)
node --experimental-websocket render.mjs ad.html /tmp/sparkmate_frames 30 9
node audio.mjs sparkmate_ad_audio.wav
/tmp/encode /tmp/sparkmate_frames 30 sparkmate_ad_audio.wav sparkmate_ad_9s.mp4
```
For another speed, use `?speed=X` for the visuals and `1/X` as the audio stretch (for example, `?speed=0.9` with stretch `1.111`), and render for `9/X` seconds.
To change copy or timing, edit `ad.html`. Every animation is a function of time inside `scene1()` to `scene5()`. If you move a beat, update the matching sound time in `audio.mjs`.
