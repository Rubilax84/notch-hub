# Code: pull requests, merge requests and builds

Status: built and wired in, a module by [modules.md](modules.md).

## What it is for

A build fails ten minutes after the push, when nobody is looking any more. A colleague waits for a review in a tab nobody has open. The hub says both, and one click opens the page.

## What it shows

**Tile:** one line, 50 pt high, for all hosts and logins. It has the most urgent item: its state in words with the title beside it, the project without its groups, the time. On the right are the numbers of reviews asked and of what is ready to merge, each left out at zero, and at one where that is what the tile says in words. A click opens the page. Its colour is that of the group the item is in:

| Group | Colour |
| --- | --- |
| Mine and broken | Red |
| A review asked | Violet |
| Ready to merge | Green |
| Running | Blue |
| Everything else, or only a trouble | Grey |

**Page:** the same groups in this order, each on a tile of its colour with a heading. Where the heading says already how each row stands, as "Ready to merge", the row does not repeat it.

1. Mine and broken: a failed check, a conflict, asked for changes.
2. A review asked of me.
3. Mine and ready to merge.
4. Running now.
5. Everything else is one line with a number, which unfolds, and is unfolded from the start when there is nothing above it: in review, open, drafts, builds that passed, were stopped, wait for a manual job or told nothing.

**A request that nobody has touched for 14 days** stands under "Everything else", grey and with its state in words: many keep one open for years, and it asks nothing of the user any more. A push, a word, a review asked or a build that ended counts as a touch.

**The user decides when a tile goes:** the pointer over it brings up a cross, "Mark as Seen", whatever it says; for VoiceOver it is an action of the tile. What the tile said is then left out of the closed notch and of the tile, and the page has it under "Everything else" with its state. With nothing else to show there is no tile, and with it no page. "Show Closed Items" in the menu of the hub ("…" or a right click) brings back all that was put away and is still there.

**A request can have several things wrong with it at once:** a failed build, a conflict, a review that asks for changes. Each is put away by itself. The tile says the first that is not, in that order, and the closed notch counts the request as long as there is one; its row on the page always says the first of all. So a review is told also while the build goes on failing, and a build that fails and is mended does not bring an old review back.

It comes back when it stands otherwise:

| Put away | Comes back with | Not with |
| --- | --- | --- |
| Build failed | another commit that fails; the same one, once it was seen to run again | a check of the same build that ends later; a build started again that fails between two askings |
| Changes requested | GitHub: a later review that asks for changes | a word, a push. GitLab does not tell when a review was, so there it comes back only after it stood otherwise |
| Conflict | the next one, after it was solved | GitHub not knowing for a while |
| Review requested | GitHub: being asked again. GitLab: only after the review was given | a word, a push |
| Building, build passed or stopped, waits for a manual job, no result | another state, another commit | the same build going on |
| Ready to merge, in review, open, draft | another state, and so a push that starts a build | a word; the host not knowing for a while |
| A host that does not answer, or a login signed out | another trouble, or the same after it was over | the same at the next asking |

`CodeState.all` is what is to be said of an item, `CodeWant` tells that apart from the next time, `CodeSeen` holds it against the marks. Together with the 14 days it decides in one place, `CodeRow.kind`, whether an item still asks for something. While a host does not know how it stands (`CodeWant.unsure`), a mark is neither forgotten nor passed over. It is forgotten when it stands so no more, when the item is gone from an answer in which every login has told all, or after 60 days. No question is asked for it.

The newest comes first in each group, by the time that its row shows. A row: a badge for the state, the title, the project with the number, the state in words, the time. The name of the host only when there is more than one. A build without a request (a push to the main branch) is a row as well: the branch in place of the title. Every row is there; the page scrolls. A click opens it in the browser; a row without a usable link only shows.

**The time beside a state is the time of that state**, "2 hr. ago", or it is called what it is, "Updated 2 hr. ago": the last change of any kind, a comment for instance. In a group whose heading is the state already, the time follows the place, and the title has the whole width.

| State | Since when |
| --- | --- |
| Build failed, passed, stopped | The end of the build. Not told by GitHub for a build elsewhere that only reports its state |
| Review requested | GitHub: when the user was last asked, or their team, if only one was. GitLab does not tell |
| Changes requested | GitHub: the last review that did so and still stands. GitLab does not tell |
| Building, conflict, ready to merge, in review, open, draft | No host tells: "Updated" |

**Closed notch:** `warning` with the number of my requests and builds that need fixing (a failed build, a conflict, changes requested), for as long as they do and were touched in the last 14 days: it stands before agents at work, and only somebody who waits for the user stands before it. Else `news` with the number of reviews newly asked, until the hub has been open or it is over. Nothing for a build that runs or succeeds. It never opens by itself. For five seconds the words name the most urgent of them ("Pay by card in two steps, To fix", "Build on main, To fix", "Larger pictures, Review"), and a click on them opens its page in the browser. The edge lights up once for each, red or purple, and keeps a still red line while something needs fixing.

**Empty:** no section without a host the user is signed in to, and none when there is nothing to show. That nobody is signed in is said in the settings, under Plugins. A host that does not answer, asks to wait or tells only a part is a quiet line at the end of the page, and only if it has told something before; its rows stay. So is a login that has told something and is signed out now ("GitHub: signed out"); its rows go, for nobody can say whether they are still so. The tile tells of these only when there is nothing else to tell, and of a part only when that login has told all of it before: where a company does not let the program see its projects it is so at every asking, and no news.

**Left out of the first version:** merging, approving, starting a build again. They change something for other people and need a design of their own.

## What counts as what

- **Ready to merge** only when the host itself says so (`mergeStateStatus` is `CLEAN` or `HAS_HOOKS`, `detailedMergeStatus` is `MERGEABLE`), it is no draft, and its build passed or there is none. GitLab says it also of a request whose pipeline was skipped or waits for a manual job: whether that is in the way is a rule of the project, and only GitLab knows it. Where it does not say so, the one is "Build stopped" and the other "Waits for a manual job". A canceled one is always "Build stopped".
- **A word we do not know is never good.** Of a request it leaves what is certain, "Open"; of a branch, "No result". So does a build that has been "running" for two hours or more: often one check waits for somebody and never ends. It hides nothing else that is known, but nothing is "ready" with it.
- **In review:** the user's own request, and somebody has still to approve it (`REVIEW_REQUIRED`, `NOT_APPROVED`). Nothing for the user to do, so it stands under "Everything else".
- **A build of a main branch** is shown when the last commit there is the user's: what others have broken is theirs to mend. It is dropped after a week. A push to another branch without a request is not shown.
- **News:** a failure is told once for its commit, also when the build is started again; a new push starts anew. What was there when a login was first asked is no news, so nothing is told right after the start of the hub.
- What two logins see is one row, the one that needs the user more.

## Where it comes from

One port, `CodeHost`: says which login it is for, and gives its requests and builds. Each host is an adapter; another one (Gitea, Bitbucket) is one more.

| | GitHub | GitLab |
| --- | --- | --- |
| Program | `gh` 2.108.0 | `glab` 1.141.0 |
| Requests | One GraphQL question: two searches, mine and asked of me, 20 each, with the reviews of mine and the times at which others' were asked | One GraphQL question: `authoredMergeRequests`, `reviewRequestedMergeRequests`, 20 each |
| Builds | In the same question: the main branches of the ten projects pushed to last, of those the user commits to (`repositoriesContributedTo`) | `events?action=pushed`, the main branches of those projects (GraphQL), then the last pipeline of each, at most five side by side |
| Ready or not | A second question, only for requests with no other hindrance. Asked of all, `mergeStateStatus` took GitHub 2 to 6 s more | In the first answer |

- **The programs hold the login, the hub never sees it.** No token is asked for, read or kept. That there is a login is seen from the name of a file, `hosts.yml` or `config.yml`, which is never opened. A program that is missing or signed out is a host less, not an error.
- **Several logins:** `gh` keeps them in folders, `~/.config/gh` and `~/.config/gh-*`, passed as `GH_CONFIG_DIR`. `glab` knows one login for each host.
- Only `github.com` and `gitlab.com` are asked, by name. Which other hosts a program knows stands only in its own files, so a company's own GitLab or GitHub needs a setting (not built).
- A reviewer in GitLab stays one after the review, so only reviews in the states `UNREVIEWED` and `REVIEW_STARTED` are asked for.
- `glab` without a login still asks and leaves its folder behind, so whoever has never used it is not asked.
- Both programs print the head of the answer with `--include`, also when they fail. `HostPrograms` reads it: 401 is signed out, and so is GitLab when it answers with 200 and a `currentUser` of null without an error, as it does to whoever has no login (not tried with a real one); 429 and GitHub's 403 or `RATE_LIMITED` are refusals, with the time in `Retry-After` or `RateLimit-Reset`.
- **A refusal of a part takes nothing else away** (`CodeReport.refusal`): when only the builds are refused, or only the second question to GitHub, the requests are told all the same, and that login still waits as long as the host says.
- Of a team that was asked only the kind is asked for, not its name: that needs a right (`read:org`) which not every login has.
- One GraphQL question to GitLab for projects with their pipelines took longer than 12 seconds and was given up. Hence the way through the pushes.
- A program found in the user's own folder may be a wrapper that chooses the login by folder. It is called from an empty folder, with the login named.

## How it is built

```mermaid
flowchart TD
  App --> Feature[CodeFeature] --> CodeHosts
  App --> Hosts[GitHubCode, GitLabCode] --> CodeHosts
  App --> MacNews --> CodeHosts
  Hosts --> HostPrograms --> Programs
  Hosts --> Programs
```

- `CodeHosts` has the rules and both ports. `CodeBook` keeps what each login told last, `CodeList` gives it out in groups with the most urgent and the counts, `CodeTidings` knows what is new, `CodePace` when each login is due.
- `HostPrograms` asks an API through a program that signs in by itself. It knows no host by name.
- `CodeAsker` asks in time, `CodeStore` keeps what the screen shows. Both know the ports only.
- `CodeSummary` chooses what the tile says, `CodeLook` gives each group its colours and symbols. `CodeTile`, `CodePage` and `CodeEntry` only draw.

## What it costs

- **While the tile or the page is on the screen:** asked once the figures are a minute old, and every minute as long as it is open.
- **While closed**, unlike other modules, it has to ask, or it could not tell of a failure: every 5 minutes, and every minute while a build of mine from the last two hours runs. Between askings there is one wait and no timer.
- **Not without a network, and not while the display sleeps,** unless [the phone](phone.md) is told of builds and reviews: then it goes on as with the display on, or nobody who is away would hear of them. Where it has stopped, it asks at once when the display wakes or the network is back, but never twice within a minute. Where it went on with the display off, waking brings no asking of its own: what is shown is up to 5 minutes old, and opening the hub asks.
- After a refusal that login waits as long as the host says, a day at most, 15 minutes if it does not say, whoever looks. The others go on. Where nobody is signed in, it asks once an hour.
- **To open the hub** asks each login that was asked a minute ago or more, also where there is no tile to look at: so whoever signs in again sees it at the next opening. That costs one program for each login, and a minute at least lies between two.
- One asking at a time, the logins side by side; each program has 15 seconds.

Measured on 2026-12-27, from an ordinary network:

| | One asking takes | Of the allowance | Of the processor |
| --- | --- | --- | --- |
| GitHub, 1 request | 1.4 s | 1 point of 5000 an hour | 0.04 s |
| GitHub, 10 requests, 5 projects | 2.5 s | 1 point | 0.04 s |
| GitLab, 3 projects | 1.9 s | about 5 calls, of 100 in a burst | 0.2 s for each call, about 1 s |

The times of reviews cost GitHub nothing that could be measured with 10 requests of the user (2.5 s before and after, 15 askings each), about 0.1 to 0.2 s with 20 in review, and no more of the allowance.

A second question to GitHub is one program and about 1.2 s more. To look which logins are there takes 7 ms, off the main thread.

## Why it asks, and is not told

Both hosts have webhooks, but a webhook is a request from their servers to an address on the internet, and a laptop has none.

- `gh webhook forward` brings them to a Mac. GitHub means it [for testing only](https://docs.github.com/en/webhooks/testing-and-troubleshooting-webhooks/using-the-github-cli-to-forward-webhooks-for-testing), for one person at a time in each repository. GitLab's page names nothing of the kind.
- A webhook is set up in each project, and [GitLab wants a maintainer for it](https://docs.gitlab.com/user/project/integrations/webhooks/). In a team's project that is not the user's own business.
- A relay of our own on the internet would work, and would see the names of private projects. It would also have to be kept running.

So the first version asks. What tells it that asking is worth it is a port of its own, `CodeNews`: `askNow`, and `hold` while it is of no use. Today `MacNews` speaks for the display and the network; opening the hub comes from the view. A relay, or a push noticed on this Mac, is one more adapter, and the module does not change.

**GitHub's [notifications](https://docs.github.com/en/rest/activity/notifications) were tried and left out.** With the `ETag` of the last answer an unchanged one really costs nothing of the allowance (304, the count stays); with `Last-Modified` alone it was a whole answer and cost a point. But they cannot take the place of the question: they tell of GitHub's own Actions and not of other checks, nothing of conflicts or of what is ready, and one of our two logins had none at all. Beside it they would mean one more program every minute, to save 12 points of 5000 an hour.

## Security

- **It only asks.** No call changes anything at a host, and nothing is marked as read.
- **Titles are private:** shown on the screen only, never logged, stored or spoken aloud by themselves. [The phone](phone.md) is told that a build has failed or a review was asked for, and the project if the user wants that, never a title, a branch or a number. The closed notch names the most urgent for five seconds, also on a shared screen (the owner's decision, 2026-12-29); all that stays says how many, not what.
- **A title comes from anyone:** control characters and those that turn text around are left out.
- **A link comes from outside:** only `https`, without a user or a port, and only the host it was asked from can become one (`CodeLink`).
- A program gets little of the hub's environment and none of its keys, such as `GH_TOKEN`; what it complains of is not read.
- All is kept in memory and gone with the hub, but for the marks of what was put away: the host, the project, the number or branch, the state, for a build its commit, and the times; of a login that does not work the host and the name of its folder. They are in the settings of the app; no title is. What the notch has lit up for is kept there as a digest.

## Open

- A company's own GitLab or GitHub, as said above.
- No real review asked of us, no open merge request and no failed build was there while building: these are tested with invented answers in the form of the hosts' schema.
- More than 20 requests of a kind: the oldest are not seen.

## Tests

`swift test --filter 'CodeHostsTests|CodeSourcesTests|CodeFeatureTests'`: scripts stand in for `gh` and `glab`, all names are invented. Each state of a request and a build from both hosts; missing, signed out, slow, refused, half an answer; two logins with the same project; news once for each commit; the pace closed, open, running, asleep and refused; `ModuleContract` in each state.

By hand: `NOTCH_LIVE=1 swift test --filter LiveCode` asks the real hosts and prints numbers only, `NOTCH_PICTURES=<folder> swift test --filter CodePictures` draws the tile and the page in each colour, `HubPictures` all modules together.
