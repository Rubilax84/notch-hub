# Claude's questions and plans, answered from the notch

Status: built, for Claude Code in a terminal, on this Mac and on a server. Tried with the real Claude Code 2.1.358 and a stand-in for the model.

## What the person sees

| Claude | The card | What a click sends |
| --- | --- | --- |
| Asks one question that takes one option | The question, and each option as a button with its description. "Click an option to send it." | The option |
| Asks one that takes several, or up to four questions | Radio buttons or checkboxes, one question after the other ("2 of 3"), "Back" and "Next". "Next" works once the question has an answer | "Send", on the last question, once each has an answer |
| Has a plan (`ExitPlanMode`) | The whole text, word for word, and the file it is kept in. "Claude then asks before each edit." | "Approve Plan", once the text was read to its end, or "Keep Planning", at any time |

"Leave to Claude" is on each of them. The card stands 60 s, as any other, and Claude's own dialog can be used meanwhile: whoever is first counts. After that Claude's dialog goes on by itself.

What was answered in the terminal turns the card into "Check in Claude" within a second or so, as with a permission: Claude does not tell its hook, only the state of the session does.

### What stays a notice

The card says "Claude has a question for you. It takes more than a yes or a no. Answer in Claude." where the hub could not answer truly:

- **Another client than the terminal** (`CLAUDE_CODE_ENTRYPOINT` is not `cli`). The desktop app has forms of its own, and what it sends by hand was not seen.
- **A question that is not understood to its last field:** a preview, another kind, one without a description, a field nobody knows, more than four at once, the same question or the same option twice, fewer than two options.
- **A question or an option with a character that is not seen,** a line break or a space around it. Claude's own dialog changes such a label and then takes it for the user's own words. An emoji can have one: `⚠️` is a sign and an invisible one behind it.
- **A plan without a text,** as when plan mode is left before anything was written, or with a field nobody knows: it could allow something the card does not say.
- **More than 64 KB** of text, or one from a helper of the session or a server of tools, which has not been seen.

Not offered: an answer in one's own words and notes, since the keyboard belongs to the terminal, and any other mode after a plan.

Codex does not bring its questions to a hook.

## How it works

`Core` has what is asked (`Ask`: leave for a tool, questions, a plan) and what is said to it (`Answer`), and knows nothing of Claude. `Choices` cannot be made with a question left open or an option that is not there, and the broker passes an answer on only when it fits what was asked; otherwise it lets the hook go.

A dialect reads a request together with the way its answers are written (`AnswerWording`): `YesOrNo` for whatever runs, the same bytes as ever and all that Codex knows; `ClaudeQuestions` and `ClaudePlan` for the others. Both keep the input as it came. So an answer can only be made from the request it belongs to: the hub names an option by its place, and the wording takes the label from what Claude itself has sent.

In `AgentsFeature`, `AnswerSheet` has the marks, `CardProgress` what was read and what a click makes of it, and `RequestStore` still only carries clicks to the broker.

### What Claude is told

All by the `PermissionRequest` hook that the plugin has already, so nobody has to update a connection.

- **Question:** "allow" with `updatedInput`: `questions` as received, and `answers` with a label for each text of a question. Several labels are joined by `, ` in the order of the options, and one with a comma or a quotation mark in it is quoted as JSON, as Claude's own dialog does it. Without the space, or unquoted, Claude takes it for the user's own words.
- **Approve:** "allow" with the input as received and `setMode` `default` for the session. Without a mode Claude goes back to the one from before planning, which may be "accept edits" or "auto", and tells the hook only that it is planning. A yes to a plan must not let edits through unasked, so the mode is always named, and no other one ever is.
- **Keep planning:** "deny" with "The user wants to keep planning. Ask what to change." Claude goes on in plan mode.

**Claude checks only the shape of what a hook sends.** It took an answer to another question for the user's word, and a label that is none. That is why the hub is strict at both ends.

### The guards

Those of [every card](architecture.md#security): a click counts only when the mouse went down on the same card, 0.4 s after the last change; a locked screen and sleep let go. Turning to another question is such a change, so a double click on "Next" marks nothing. No option can be chosen before all of them were on the screen, and each question has to be read by itself.

Every text goes through `visible`. The words of a question are in the system font where that shows them as they are, and else drawn sign by sign (`ProseText`): letters written from the right, very long ones and those with many lines. A plan is always drawn sign by sign, with its Markdown as it stands: a heading or a link that is only shown as one could hide a part.

## Performance

Nothing is asked for or polled. A plan of 64 KB is on the screen after 0.05 s and options of 64 KB after 0.16 s, on the Mac of development in a debug build.

## What was tried

2026-12-29, Claude Code 2.1.358 in `tmux`, a home folder of its own, a stand-in for the model; the built `notch-hook`, and the engine, the store and the card of the app in a window that is on no display, with clicks of a mouse. What the model was told was compared, character for character, with what it is told when the same is answered by hand.

| Case | What happened |
| --- | --- |
| One question | The same as by hand |
| Several options, one with a comma; that one alone | The same as by hand |
| Three questions, one after the other | The same as by hand |
| A plan approved, "accept edits" before planning | The same as "manually approve edits" by hand; the mode was `default`, and Claude asked about the next edit |
| Keep planning | Claude was told why and stayed in plan mode |
| Answered by hand, a question and a plan, here and on the server | The card had nothing left to click after a moment, nothing was sent |
| Nobody answers | The card went after 60 s, Claude's dialog stayed and could be used |
| Two requests in one message | Each got its own answer, also the one behind Claude's open dialog |
| An option with an invisible character; plan mode left without a plan | A notice |
| A question and a plan through the helper `notch-remote`, run on this Mac with a shell in the place of `ssh` | The same as by hand |

**Not tried:** the desktop app, other versions of Claude Code, a real model, a server over a network, VoiceOver by ear.

## Known gaps

- Whoever types in Claude's dialog while the notch answers goes on typing into Claude's prompt, and Return sends that.
- Claude approves the text that is in the plan's file at that moment. If the file is changed while the card stands, the card shows the text from before, and so does Claude's own dialog.
- What passes for a plain sign is spelled out in a question too, such as the short dash in `2⟨U+2013⟩3 days`. The rule is one for all texts of the hub.
