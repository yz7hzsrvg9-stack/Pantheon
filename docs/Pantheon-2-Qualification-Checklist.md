# Pantheon 2.0 — Native Qualification Checklist

For the owner, on the real Macs. Each line says what to do and what you should see. Tick only what you have seen.

Use test conversations, not personal ones. Before starting, back up `~/Library/Application Support/Pantheon` (or wherever 1.1 keeps its encrypted archive) and `~/Library/Preferences/com.david.pantheon.plist`, so 1.1 can be restored exactly.

## 1. Build (Leopard 10.5.8, Xcode 3.1.4)

- [ ] Clean, then build Release. **See:** no errors. Note any new warnings.
- [ ] `lipo -info` on the executable. **See:** `ppc i386`.
- [ ] Get Info on the built app. **See:** the new icon, with a transparent background (no white square) in the Finder and in the Dock.

## 2. Nothing has changed for 1.1 users (G5, Intel Leopard, iBook G3 Tiger)

- [ ] Open Pantheon 2.0 with the 1.1 settings and conversations. **See:** every conversation, folder, tag and setting as before.
- [ ] With no new choice made, chat with each provider you have a key for (streaming, a follow-up question). **See:** behaves as 1.1. List any provider not tried.
- [ ] Custom endpoint on the LAN, as in the 1.1 test. **See:** works as in 1.1.
- [ ] Quit and reopen twice. **See:** nothing lost.
- [ ] Open the same data again with Pantheon 1.1. **See:** 1.1 reads it (new information is extra keys that 1.1 ignores).
- [ ] Pantheon > About Pantheon. **See:** a landscape window, the artwork on the left, the text readable, nothing clipped.

## 3. Edit, Regenerate, long conversations (any provider)

- [ ] Send three messages. Command–Option–E twice. **See:** the second-to-last message in the field; the status line says you are editing.
- [ ] Press Esc. **See:** your earlier text back in the field; the conversation unchanged.
- [ ] Edit again, change the text, press Return. **See:** that message and everything after it replaced by the edited message and a new reply; nothing duplicated. Quit and reopen: the same.
- [ ] Command–Option–R. **See:** the last reply replaced by a new one.
- [ ] Command–Option–R, then Stop at once. **See:** the notice "Regenerate was stopped, so the previous reply has been kept", with the previous reply.
- [ ] Regenerate with the network unplugged. **See:** a connection notice, the previous reply kept; plug in and send again: works.
- [ ] A long conversation (paste long text a few times). **See:** the long-conversation notice once. Conversation > Continue from a Summary: a new conversation, a summary as the first reply, the original unchanged. Send a follow-up: the reply knows the summary.

## 4. Reasoning level and costs (cloud)

- [ ] OpenAI with a reasoning model: Conversation > Reasoning > Low; send. **See:** a reply; the status line shows "reasoning low". (To confirm it reached OpenAI, compare the reply time or usage with Model Default.)
- [ ] The same with a model that has no reasoning levels. **See:** a reply, and the notice that the level was not accepted and is back to Model Default. The next message sends normally.
- [ ] Conversation > Model Prices…: enter prices. **See:** "about $…" in the status line; point at it for the detail. Clear the prices: no cost shown (never $0).

## 5. Minerva (G5 with Minerva; then Intel Leopard)

- [ ] Open Minerva; wait until ready. Pantheon Preferences: Minerva, Test / Refresh. **See:** "Connected. Found 1 model from Minerva" (or 2), and "Minerva Lite" in the model menus.
- [ ] Turn off Wi-Fi/Ethernet. Have a multi-turn conversation. **See:** replies stream; while Minerva reads, the status line shows "Minerva is reading your message: N of M tokens".
- [ ] Note for each of the first three turns: the time to the first word, and the figures in the status-line tooltip (tokens read, seconds, reused, tokens a second). **See:** later turns read only the new message (reused tokens high).
- [ ] Ask "What is today's date?" **See:** the right date, with no web search.
- [ ] Stop a reply part-way; send another message. **See:** both Pantheon and Minerva carry on normally.
- [ ] Edit an earlier message and Regenerate (as in section 3). **See:** correct answers, nothing from the removed messages.
- [ ] Two conversations side by side: tell each a different "secret word", then ask each for its word. **See:** no mixing.
- [ ] Quit Minerva; send. **See:** a plain connection notice. Reopen Minerva; Regenerate Reply. **See:** works, and the tooltip shows reused tokens (saved state survived the restart).
- [ ] Quit and reopen Pantheon; continue a Minerva conversation. **See:** correct context.
- [ ] Try to attach a file, drop a file on the message field, and Generate Image. **See:** a clear explanation each time; nothing sent.
- [ ] A conversation long enough for Minerva Lite's window. **See:** the notice "Older messages were left out of this reply"; the conversation in the window unchanged.
- [ ] Record memory used (Activity Monitor) by Pantheon and Minerva.

## 6. Tavily (with an authorised key)

- [ ] External Knowledge On, search provider Tavily, model Minerva. Ask about something from this week. **See:** a notice "Tavily's answer, from the web (not written by Minerva)" with source links, before Minerva replies; then Minerva's reply.
- [ ] The same with a cloud model. **See:** 1.1's behaviour (five results, the planner step).
- [ ] With the network off, model Minerva, External Knowledge On. **See:** the lookup fails plainly and Minerva still answers.
- [ ] A wrong Tavily key. **See:** a clear notice; chat still works.

## 6a. Minerva on another Mac (Bonjour)

On the MacBook, Minerva with "Let other Macs on this network use Minerva" ticked. On another Mac, in Terminal, `dns-sd -B _minerva._tcp` lists it (Control-C to stop).

- [ ] Other Mac: Preferences, Minerva, **Find**. **See:** after about five seconds the menu lists the MacBook by name and the address becomes `http://david-robinsons-macbook.local:8642/v1`. Test / Refresh succeeds; a message gets a reply.
- [ ] Other Mac: choose **This Mac** in the menu. **See:** the address returns to `http://localhost:8642/v1`. Type an address by hand. **See:** typing still works and the menu says "Address typed above".
- [ ] Other Mac, Minerva set to This Mac with no Minerva running there: send a message. **See:** "Connection failed", then an offer to use the MacBook's Minerva. **Use It**, then send again. **See:** a reply. The offer comes only once per launch.
- [ ] MacBook itself: **Find**. **See:** "Only this Mac's Minerva was found" (or the other Macs), with This Mac still chosen; Test / Refresh succeeds.
- [ ] Sharing off in Minerva: **Find**. **See:** "No Minerva found. Is sharing on in Minerva? See Help."
- [ ] Tiger (iBook G3): Find works the same way.
- [ ] Other providers: the Custom model row looks and works as before.

## 7. Display and Tiger

- [ ] At 1280 × 800: the status line, model menu and buttons readable; nothing overlaps.
- [ ] iBook G3, Tiger 10.4.11: sections 2 and 3 with a cloud provider, plus Minerva on another Mac by its address.

Send back: the ticks, the Minerva timings, any notice text that looked wrong, and screenshots of anything odd. Never send API keys.
