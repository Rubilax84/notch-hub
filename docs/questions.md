# Claude's questions and plans, answered from the notch

Status: built, for Claude Code in a terminal, on this Mac and on a server. Tried with the real Claude Code 2.1.358 and a stand-in for the model.

## What the person sees

| Claude | The card | What a click sends |
| --- | --- | --- |
| Asks one question that takes one option | The question, and each option as a button with its description. "Click an option to send it." | The option |
| Asks one that takes several, or up to four questions | Radio buttons or checkboxes, one question after the other ("2 of 3"), "Back" and "Next". "Next" works once the question has an answer | "Send", on the last question, once each has an answer |
| Has a plan (`ExitPlanMode`) | The whole text with headings and lists to be told by the eye, and the file it is kept in. "In Manual Claude asks before each edit, in Auto it goes on by itself.", and in which of the two it worked before the plan, where that is known | "Approve in Manual" or "Approve in Auto", once the text was read to its end, the one from before in colour; or "Keep Planning", at any time. With a mode chosen in the settings (Sessions, "After You Approve a Plan") there is one button, "Approve Plan", and the line above says how Claude goes on. With "As Before the Plan" chosen there, the one button names the mode from before, "Approve in Auto", "Approve in Manual" or "Approve in Accept Edits"; where it is not known both stand there as usual |

"Leave to Claude" is on each of them. The card stands ten minutes, enough to read a plan, and Claude's own dialog can be used meanwhile: whoever is first counts. What is left is told quietly: "9 min", and in seconds only in the last minute. When it is up the card says for 8 s "The time to answer here is up. Answer in Claude.", with "Open Session" where there is a window. Marks that were made are not sent, and Claude's dialog goes on by itself.

What was answered in the terminal turns the card into "Check in Claude" within a second or so, as with a permission, for 8 s at most: Claude does not tell its hook, only the state of the session does. A click that came too late, or an answer that may not have arrived, leaves such a card for the same 8 s.

### What stays a notice

The card says "Claude has a question for you. It takes more than a yes or a no. Answer in Claude." where the hub could not answer truly:

- **Another client than the terminal** (`CLAUDE_CODE_ENTRYPOINT` is not `cli`). The desktop app has forms of its own, and what it sends by hand was not seen.
- **A question that is not understood to its last field:** a preview, another kind, one without a description, a field nobody knows, more than four at once, the same question or the same option twice, fewer than two options.
- **A question or an option with a character that is not seen,** a line break or a space around it. Claude's own dialog changes such a label and then takes it for the user's own words. The invisible parts of an emoji (`⚠️`, `👩‍💻`) do not count.
- **A question or an option of nothing but emoji:** there is nothing to read.
- **Two options of one question that look the same,** such as `Yes` with a Latin and with a Cyrillic "е", or `1-2` and `1–2`: nobody could know which one they choose. So are those that differ only in the emoji around them ("✅ Tests", "❌ Tests").
- **A plan without a text,** as when plan mode is left before anything was written, or with a field nobody knows: it could allow something the card does not say.
- **More than 64 KB** of text, or one from a helper of the session or a server of tools, which has not been seen.

Not offered: an answer in one's own words and notes, since the keyboard belongs to the terminal, and another mode after a plan than Manual and Auto; "accept edits" only where it is gone back to.

Codex does not bring its questions to a hook.

### Emoji and colours

**The emoji before and after the words of an option, a description, a topic and a question are not shown,** nor the space beside them (`BareWords` in `VisibleText`). One among the words stays: without it a sentence could say something else. Digits and signs that are text on their own (`1`, `#`, `©`, `→`, `✓`) stay unless they are written to be drawn as emoji. What is hidden in an emoji is spelled out as anywhere else. A plan keeps all of its text. What is sent never changes: Claude gets its own label back, with the emoji.

**An option that begins with an emoji of a known meaning has a quiet colour** (`Question.Option.Tone`): red for ⛔ 🛑 ❌ 🚫 🔴, yellow for ⚠️ 🟡 🟠 🚧, green for ✅ ✔️ 🟢, blue for ℹ️ 🔵 💡. By the first emoji only, and never by words: the colour is what Claude has said. VoiceOver says it before the option ("Warning, Delete it"). A symbol stands there only when macOS is told to differentiate without colour. What is chosen has an orange edge and a filled mark, and keeps its colour.

## How long a card stands

**Its time runs from when it is in front,** not from its arrival: one that waits behind a plan is not gone before anybody has seen it. But it never stands longer than its asker waits, and that runs from the arrival. So the end is the earlier one of the two:

- in front since + the time of its kind,
- arrival + what its hook waits, less 10 s.

| | In front | The hub is done, from the arrival | The hook waits | The agent ends its hook |
| --- | --- | --- | --- | --- |
| Claude: a question, a plan | 600 s | 660 s | 670 s | 690 s |
| Claude: a permission, a notice | 60 s | 660 s | 670 s | 690 s |
| Claude, by a connection or a helper of 0.6.1 or earlier: everything | 60 s | 60 s | 70 s | 90 s |
| Codex | 60 s | 20 s | 70 s, on a server 25 s | 30 s |

The hook for [a turn that was stopped](connect.md#a-turn-that-was-stopped) is about no card: it waits 0.3 s at most until it was read, and Claude would end it after 10 s.

The hub has to be the first to be done, then the hook, then the agent; `HookTimesTests` and `helper/tests/catalogue.rs` hold that order for Claude, and the latter for Codex on a server. On this Mac Codex would end its hook before that gives up, but only if the hub hangs, and then Codex asks by itself; it stays so because [its program stays as it is](connect.md#how-it-is-built). The 60 s more than a plan needs are for a permission that has come together with it: it still has its whole minute afterwards.

- **The hook says how long it waits** (`NOTCH_PATIENCE`, by `--patience` on its command line). That belongs to the line in the plugin and not to the program: Claude reads the line once for a session, together with its own limit, while an update of the app puts another program in the same place. So a session that began before the update goes on with 60 s, and the time on its cards is true. What says nothing is taken for one of before. An environment variable of a project counts for nothing.
- **Only the first time in front counts.** A request stays in front until it is over. A notice goes behind a request that comes; its time runs on, and it comes again for what is left of it.
- **A question or a plan that ran out behind another** is told of in the same way when its turn comes, unless it was answered meanwhile. A permission that ran out there goes without a word, as in front. For that three have to wait at once, or it is one of Codex, which asks in its own terminal after 20 s.
- **The hook is one small process that sleeps** and one open connection: 32 at most here and for each server, and 64 cards of one source. Whoever comes then is asked by the agent.
- **It is let go at once** by sleep, a locked screen, "Answer Requests from the Notch" switched off, the end of the hub however it ends, and a server that goes away. Claude's dialog stands all that time and can be used.

`CardTime` has the rule and `CardTimes` the figures. The broker applies them each time its list changes, for only it knows which card is in front.

## How it works

`Core` has what is asked (`Ask`: leave for a tool, questions, a plan) and what is said to it (`Answer`), and knows nothing of Claude. `Choices` cannot be made with a question left open or an option that is not there, and the broker passes an answer on only when it fits what was asked; otherwise it lets the hook go.

A dialect reads a request together with the way its answers are written (`AnswerWording`): `YesOrNo` for whatever runs, the same bytes as ever and all that Codex knows; `ClaudeQuestions` and `ClaudePlan` for the others. Both keep the input as it came. So an answer can only be made from the request it belongs to: the hub names an option by its place, and the wording takes the label from what Claude itself has sent.

In `AgentsFeature`, `AnswerSheet` has the marks, `CardProgress` what was read and what a click makes of it, and `RequestStore` still only carries clicks to the broker.

### What Claude is told

All by the `PermissionRequest` hook that the plugin has. A connection of before answers them as well, within its 60 s.

- **Question:** "allow" with `updatedInput`: `questions` as received, and `answers` with a label for each text of a question. Several labels are joined by `, ` in the order of the options, and one with a comma or a quotation mark in it is quoted as JSON, as Claude's own dialog does it. Without the space, or unquoted, Claude takes it for the user's own words.
- **Approve:** "allow" with the input as received and `setMode` for the session: `default` for Manual, `auto` for Auto. Without a mode Claude goes back to the one from before planning, which may be "accept edits" or "auto", and tells the hook only that it is planning. A yes to a plan must not let edits through unasked, so the mode is always named, and it is the one on the card.
- **How it worked before** Claude's own hooks tell. The hook of a plan is told only `plan`, and Claude has no event for a change of the mode; but `UserPromptSubmit` and `Stop` have the documented field `permission_mode`. The plugin has a line for each of the two with `--mode` ([connect.md](connect.md#how-a-session-works)), and `ClaudeModes` keeps the last mode of each session that is not `plan`, in memory only, 256 for each computer. The mode of a plan that was approved from here is kept too, once the answer has gone out whole: Claude goes on in it, and its hooks tell of it only at the end of the turn. What they say later counts. "Default", "auto" and "acceptEdits" are known by it; after any other the mode counts as unknown, never as the one before that.
- **Until a session has told something,** as after a new start of the hub, its own record on this Mac is read (`ModeBeforePlan`): the last `permissionMode` at the top of a line that is not `plan`, from the last 16 MB. The record is undocumented. On a server there is no such way.
- **It is not known** where a session began with a plan, and in a session that runs since before the update of the plugin or the helper. Where the mode was changed by Shift+Tab without a word after it, it is the one from before.
- **Why the hub does not just leave the mode out:** Shift+Tab goes through "accept edits" on its way to planning, and Claude then goes back to that, from Manual and from Auto alike (2.1.358, seen). Nobody would have said so. So the mode is always named to Claude, and it is the one that is written on the button or above it.
- **Keep planning:** "deny" with "The user wants to keep planning. Ask what to change." Claude goes on in plan mode.

**Claude checks only the shape of what a hook sends.** It took an answer to another question for the user's word, and a label that is none. That is why the hub is strict at both ends.

### The guards

Those of [every card](architecture.md#security): a click counts only when the mouse went down on the same card, 0.4 s after the last change; a locked screen and sleep let go. Turning to another question is such a change, so a double click on "Next" marks nothing. No option can be chosen before all of them were on the screen, and each question has to be read by itself.

### The words

Questions, options and plans are read, not run. So they have a rule of their own beside that for commands (`Prose` in `VisibleText`): dashes, quotes, arrows, the no-break space, letters of any alphabet in any mix and emoji among the words stand as they are. What is not seen is spelled out as in a command: controls of direction, signs without a width outside an emoji, tags, control characters, other spaces. The file of a plan is a path and keeps the rule for commands.

They are in the system font, laid out by the system, also where they are written from the right (`ProseText`). Very long ones, those with many lines and rare alphabets are drawn sign by sign.

A plan is Markdown, and no mark of it is taken away: a heading or a link that is only shown as one could hide a part. `PlanLine` reads it line by line and knows headings, lists, fenced blocks, `` `code` `` and `**strong**`; all else is plain text, links and tables too. `PlanText` gives headings weight, hangs the lines of a list behind their number, sets code in the font of commands and the marks in the quiet colour. A space at the end of a line is a faint dot, and more than three empty lines are told by their number. Code with letters written from the right is drawn sign by sign, since the system would turn its parts around. So is a plan of more than 300 lines, with the numbers of its lines: each line is a view, and a stack that makes them only when needed guesses its height and was seen to call a plan read with much of it still below.

The file stands at the end, quietly: it is what Claude goes by after a yes.

## Performance

Nothing is asked for or polled. The time that is left is drawn anew once a minute, and each second only in the last one. A plan of 64 KB is on the screen after 0.06 s, one of 300 lines full of marks, the slowest there is, after 0.26 s, and options of 64 KB after 0.19 s, on the Mac of development in a debug build.

## What was tried

2026-12-29, Claude Code 2.1.358 in `tmux`, a home folder of its own, a stand-in for the model; the built `notch-hook`, and the engine, the store and the card of the app in a window that is on no display, with clicks of a mouse. What the model was told was compared, character for character, with what it is told when the same is answered by hand.

| Case | What happened |
| --- | --- |
| One question | The same as by hand |
| Several options, one with a comma; that one alone | The same as by hand |
| Options with emoji (`⚠️`, `✅`, `👩‍💻`), Russian words, dashes and quotes, one and several | The same as by hand |
| An option with a no-break space | Claude got it as it had written it. By hand its dialog makes a plain space of it and then takes it for the user's own words |
| Three questions, one after the other | The same as by hand |
| A plan approved, "accept edits" before planning | The same as "manually approve edits" by hand; the mode was `default`, and Claude asked about the next edit |
| 2026-12-31, "As Before the Plan", on this Mac and through `notch-remote` with the plugin for servers: Auto and then Shift+Tab, "accept edits" and then `/plan` | One button with that mode; Claude worked on in it, also where it would have gone back to another by itself. From Manual by Shift+Tab: Manual (this Mac only) |
| The same, with a session that began in plan mode | Both buttons; Manual was clicked and it worked on in that |
| Keep planning | Claude was told why and stayed in plan mode |
| Answered by hand, a question and a plan, here and on the server | The card had nothing left to click after a moment, nothing was sent |
| Nobody answers, by the connection of 0.6.1 | The card went after 60 s, Claude's dialog stayed and could be used |
| A plan approved after three minutes, the built plugin | The same as at once; a permission of another session that had waited behind it came to the front with its 60 s, and its command ran |
| Answered in the terminal after a minute and a half | "Check in Claude" within a second, the hook was let go, the card went 8 s later |
| The hub quits after a minute and a half | The hook ended in silence, Claude's dialog stayed and could be used |
| The hub is killed while a card stands | The same |
| The screen is locked while six cards stand | All went at once, no hook waited on, every dialog could be used |
| Ten minutes run out, with a mark made | "The time to answer here is up" after 600 s, for 8 s; nothing was sent, the hook ended, the dialog could be used |
| The plugin of 0.6.1 with this hub: a question, a plan, a permission | 60 s and a true time, then the same notice; the plan and the permission were answered |
| The app is replaced while a session runs | That session goes on with 60 s. The next one had ten minutes, without a click: Claude reads the plugin in place |
| A question through `notch-remote`, answered after two and a half minutes | The same as by hand |
| Two requests in one message | Each got its own answer, also the one behind Claude's open dialog |
| An option with an invisible character; plan mode left without a plan | A notice |
| A question and a plan through the helper `notch-remote`, run on this Mac with a shell in the place of `ssh` | The same as by hand |

**Not tried:** the desktop app, other versions of Claude Code, a real model, a server over a network, VoiceOver by ear.

## Known gaps

- **A plan in Claude's sidebar brings no card.** By Claude's documentation `/plan` can open the plan beside the conversation since 2.1.346 (fullscreen, 110 columns or more), and then goes on without the tool `ExitPlanMode` that a card comes from. No event tells that such a plan waits. Plan mode itself brings its card as before, also in fullscreen and by Shift+Tab where there is no sidebar: tried on 2027-01-02 with 2.1.358 in a folder of its own. The sidebar did not come up in that trial. A hook whose matcher names `ExitPlanMode` would bring plan mode back, by the documentation, and take the sidebar and its comments from the user: so the hub's plugin does not.
- While a plan stands in front, a permission of another session waits behind it, with only the count to tell of it. One of Codex is then back in its terminal after 20 s, before anybody has seen it here.
- Whoever types in Claude's dialog while the notch answers goes on typing into Claude's prompt, and Return sends that.
- Claude approves the text that is in the plan's file at that moment. If the file is changed while the card stands, the card shows the text from before, and so does Claude's own dialog.
- Which options look the same is known only as far as the lists for commands go: `l` and `I`, or `–` and `—`, count as different.
