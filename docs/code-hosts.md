# Code: pull requests, merge requests and builds

Status: design, a module by [modules.md](modules.md). Next after the limits and the Mac load.

## What it is for

A build fails ten minutes after the push, when nobody is looking any more. A colleague waits for a review in a tab nobody has open. The hub says both, and one click opens the page.

## What it shows

**Open hub:** one list for all hosts and logins, what needs the user first.

1. Mine and broken: a failed check, asked for changes, a conflict.
2. A review asked of me.
3. Mine and ready to merge.
4. Running now.
5. Everything else is one line with a number, which unfolds.

A row: a symbol for the state, the title, the project with the number, how long ago. The mark of the host only when there is more than one. A build without a request (a push to the main branch) is a row as well: the branch in place of the title. At most eight rows. A click opens the page in the browser.

**Closed notch:** `news` for a build of mine that failed and for a review newly asked, until the hub has been open. Nothing for a build that runs or succeeds. It never opens by itself.

**Empty:** no section without a host the user is signed in to, and none when there is nothing to show.

**Left out of the first version:** merging, approving, starting a build again. They change something for other people and need a design of their own.

## Where it comes from

One port, `CodeHost`: says which login it is for, and gives its requests and builds. Each host is an adapter; another one (Gitea, Bitbucket) is one more.

| | GitHub | GitLab |
| --- | --- | --- |
| Program | `gh` | `glab` |
| Requests | One GraphQL question: two searches, mine and asked of me | One GraphQL question: `authoredMergeRequests`, `reviewRequestedMergeRequests` |
| Builds | State of the last commit in the projects pushed to last, in the same question | `events?action=pushed`, then the last pipelines of those projects, at most five side by side |
| Measured | 1.2 s, 1 point of 5000 an hour | 0.8 s, and about 2 s for the builds |

- **The programs hold the login, the hub never sees it.** No token is asked for, read or kept; `hosts.yml` and the like are not opened. A program that is missing or signed out is a host less, not an error.
- **Several logins:** `gh` keeps them in folders, `~/.config/gh` and `~/.config/gh-*`, passed as `GH_CONFIG_DIR`. `glab` knows one login for each host and may know several hosts.
- One GraphQL question to GitLab for projects with their pipelines took longer than 12 seconds and was given up. Hence the way through the pushes.
- A program found in the user's own folder may be a wrapper that chooses the login by folder. The adapter calls it from an empty folder and names the login itself.

## What it costs

While the hub is open: asked when the figures are older than a minute. While closed, unlike other modules, it has to ask, or it could not tell of a failure: every 5 minutes, and every minute while a build of mine from the last two hours runs. Not while the display sleeps or there is no network. After a refusal for asking too often it waits as long as the host says. One asking at a time; each program has 15 seconds.

## Why it asks, and is not told

Both hosts have webhooks, but a webhook is a request from their servers to an address on the internet, and a laptop has none.

- `gh webhook forward` brings them to a Mac. GitHub means it [for testing only](https://docs.github.com/en/webhooks/testing-and-troubleshooting-webhooks/using-the-github-cli-to-forward-webhooks-for-testing), for one person at a time in each repository. GitLab's page names nothing of the kind.
- A webhook is set up in each project, and [GitLab wants a maintainer for it](https://docs.gitlab.com/user/project/integrations/webhooks/). In a team's project that is not the user's own business.
- A relay of our own on the internet would work, and would see the names of private projects. It would also have to be kept running.

So the first version asks. What tells it that something has changed is a port of its own, `CodeNews`: a stream of "ask now". Today it speaks on opening, on waking and when the network is back. A relay, or a push noticed on this Mac, is one more adapter, and the module does not change.

GitHub's [notifications](https://docs.github.com/en/rest/activity/notifications) name finished builds and asked reviews, and an unchanged answer costs nothing of the allowance. They may replace the question every 5 minutes for GitHub; to be tried while building, since our first try got no mark of the last change to send back.

## What can go wrong

- **Old "running" builds** that never end: only those of the last two hours count as running.
- **A failure told twice:** each is told once for its commit; a new push starts anew.
- **Titles are private:** shown on the screen only, never logged, stored or spoken aloud by themselves.
- **A link comes from outside:** only `https` and only the host it was asked from is opened.

## Tests

Each state of a request and a build from both hosts, with invented answers; an unknown state is shown as unknown, never as good. Missing, signed out, slow, refused, half an answer. Two logins with the same project give one row. News once for each commit. Pace: closed, running, asleep, refused. `ModuleContract` in each state.
