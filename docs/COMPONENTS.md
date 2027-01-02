# nicotina's components: design

*Draft, 2026-11-26. Step N2 is cy-pca/nicotina#47; the rest isn't built. Section 7 lists the decisions, the ones taken and the ones open.*

nicotina's TX.WTF views become components that another Ariadne app can mount beside its own
views: sign-in, the profile, the feed and posts, and direct messages. The first app to use them
is the sublevels client (cy-pca/sublevels `client/`, `docs/CLIENT_UI.md` §1, §4.1, §4.3, CU-D3,
CU-D5). It mounts these views in its own window, signed in once to TX.WTF, and lists TX.WTF DMs
in its one list of conversations.

**The dependency runs one way.** The sublevels client depends on nicotina's components. nicotina
depends on nothing from sublevels or Direct Connect (Joe, 2026-11-26: "nicotina is really just
meant to communicate with txwtf, sublevels-client should build on that"). The components are
TX.WTF only. They have no Direct Connect code, no hub ports and no DC host features. Where this
note names sublevels, it's as a consumer whose own design lives in cy-pca/sublevels.

nicotina's rules hold for the components as for the app:

- **documents only:** the components are `.ari` files and run in stock `ari` and `arigl` from
  cvcpkg. Anything they need from a host is a generic libcvc feature;
- **the terminal is first-class:** each component works in `ari` with FTXUI and tvision, over
  SSH, and in `arigl` and the browser. A component is done only when an `ari snapshot` test
  covers it, mounted in a host as well as inside nicotina;
- **nicotina keeps working exactly as today:** the same windows, menus, tray, `--start` deep links
  and launcher. `tests/run.sh`, `tests/local.sh` and `tests/e2ee.sh` pass unchanged at every step.

## 1. What exists

- **`nicotina.ari` is already a module.** `main.ari` loads it once for each site
  (`load: nicotina.ari`, repeated, `as: nicotina`). Its link holes are `args` (ro), `ui` (rw: its
  view state and `ui.cmd`, the commands its menus send), `fleet` (ro) and `peers` (ro). The top of
  `nicotina.ari` documents loading it from another document. But it is one module: the sign-in
  windows and the whole TX.WTF window, with every view in it. A host can only have all of it,
  and only as windows of its own.
- **The views are units already.** `ui/signin.ari`, `ui/app.ari`, `ui/home.ari` (profile),
  `ui/feed.ari` (feed, post), `ui/card.ari`, `ui/social.ari` (tags, alerts, search, compose,
  viewer), `ui/dm.ari`, `ui/mail.ari` and `ui/admin.ari` hold `units:` only. `nicotina.ari`
  imports them and includes the windows.
- **The logic is one program.** `nicotina.ari`'s `on_tick:` is about 4,300 lines: 288 `defun`s
  defined again each time a command runs, then about 120 `(if (= cmd ...))` branches over one
  `ui.cmd`, with one `ui.busy`. Its `functions:` block holds one function (`use-site`). The state
  it keeps is at the module's root: `ui.*`, `app.*`, `me.*`, `prof.*`, `feed.*`, `post.*`, `dm.*`,
  `cache.*`, `news.*`, and so on. Calls (`components/calls.ari`) keep `callctl.*` (the signalling),
  `callin.*` and `callon.*` (libcvc's call components' dialog and window) and `dm.missed.*`.
- **The session is the host's.** Sign-in posts `/user/login` with `capture_auth`. The host keeps
  the token as the credential `txwtf.<host>` (`site.ari`'s `site-cred`), bound to the site's
  origin, and every request names it (`auth:`). The document never holds the token. With
  `--credential-store` the host keeps it across runs. The end-to-end keys are the host's too
  (`--e2ee-store`, the `e2ee-*` verbs).

Checked on the packaged `ari` 4.0.9+cvc.1 (cvcpkg.org), with throwaway documents:

| Question | Answer |
|---|---|
| Can a host put a `load:` inside one of its own windows, in a tab? | Yes. The module's `root:` widgets are drawn where the `load:` stands, beside the host's own widgets. |
| Does that module keep its own state? | Yes, at `includes.<as>`. A `link:` hole (`session: {to: txwtf, mode: rw}`) reads and writes the host's `txwtf.*`. |
| Does its `on_tick:` run? | Yes, and it writes through the hole. |
| Does a mount in a tab that isn't showing run? | **No.** Its `on_tick:` doesn't run and its state isn't made until the tab is shown. Section 3.3 follows from this. |
| Can a function in `functions:` see a variable the calling program `set`? | **No**, it's a `NameError`. Section 6, step N2, follows from this. |

**libcvc's app shell.** ARIADNE_SHELL.md's `mounts:` (SH1, transfix/libcvc#1566) is still an open
pull request, and SH7 (grants) and SH11 (credentials per principal) aren't started. The components
don't wait for any of them. They're static `load:`s, which every packaged host has had since
3.7. When the shell lands:

- an app the shell mounts (the sublevels client, nicotina) loads its components as it does on its
  own. ARIADNE_SHELL.md 4.12: "What it loads inherits it", so the components run as the app's
  principal and share its credentials;
- under SH11, each app's credentials are its own, so the sublevels client and nicotina, mounted
  side by side in one shell, each sign in once. One sign-in shared between two apps is decision
  CD-4.

## 2. The components

Each component is one file, addressed as `cvc://components/nicotina/<name>.ari` (section 5):

| Component | What it shows and does | From today's |
|---|---|---|
| `session` | No widgets. One site's session: which site, whether it's signed in, who you are, the poll for notifications and new DMs, the posts to the host's bell, and sign-out. Every other component reads it. | `nicotina.ari`'s `init:`, `use-site`, `resume`, `poll`, `signout` |
| `signin` | The sign-in form (username, password, the emailed code, Advanced options, the Site combo with the site's logo and tagline), a new account's form, and in a terminal a **pairing code** (3.5) | `ui/signin.ari` and its commands |
| `profile` | Anyone's profile: the banner, the card, Posts, Replies and Balances, Follow, Message, Block, and your own Settings and Calls (your call rules, `GET/PUT /calls/policy`, and whom you've blocked) | `ui/home.ari`, the `profile`/`user`/`tab`/`follow`/`block`/`calls-save` commands |
| `feed` | The feed (Following, Everyone, Friends) and a hashtag's, the post cards, a post opened whole with its replies and reply box, Like, Dislike, Repost, Delete, a new post with attachments, and the viewer | `ui/feed.ari`, `ui/card.ari`, `ui/social.ari`'s compose and viewer |
| `dm` | Your conversations and one conversation, plaintext and end-to-end encrypted (the `e2ee-*` verbs), and the key controls (Back up, Restore, New keys). Call and Video call show in nicotina alone, whose controller does the calls (`components/calls.ari`); the component never shows them | `ui/dm.ari` and the `dm-*` commands |
| `window` | The whole TX.WTF window as today: the bar, Back and Forward, and every view, including tags, alerts, search, mail and admin. It mounts the four above. | `ui/app.ari`, `nicotina.ari`'s windows |
| `api` | No widgets: the functions that call TX.WTF with a session (3.2). A host may import it. | the request helpers in `on_tick:` |
| `calls` | Calls on a session: TX.WTF's signalling driving libcvc's incoming-call dialog and call window. A host imports it and mounts an instance per session (3.14). | nicotina's calls controller (C3) |

Alerts, search, mail and admin stay inside `window` at first. They can become components of
their own the same way later.

nicotina itself becomes `main.ari`, unchanged, loading `nicotina.ari`, which is now `session`
plus `signin` plus `window`. Section 6 orders the work.

### 2.1 The shape of a component file

As built (N4.2, then N5a–N5d), the views, their units and their logic stay in nicotina's libraries
under `share/nicotina/ui/` (`feed.ari`, `home.ari`, `dm.ari`, ... and `controller.ari`, nicotina's
controller as `nic-init` and `nic-tick`). Each component is a short file in
`share/nicotina/components/` that imports only the libraries its views need, runs a small
controller of its own over its own state, and draws only its own views:

```yaml
# components/feed.ari
meta: {name: TX.WTF feed, min_libcvc: 4.0.9}
requires: [net, net.auth, json-parse, state-set-tree, {name: clipboard-set, optional: true}, ...]
import:                      # its views and what they need, never ui/views.ari or the controller
  - ../site.ari
  - api.ari
  - session.ari
  - ../ui/api.ari
  - ../ui/text.ari
  - ../ui/signin.ari
  - ../ui/nav.ari
  - ../ui/card.ari
  - ../ui/feed.ari
  - ../ui/social.ari
functions: |                 # feed-init, feed-tick, its show-entry and on-signed-in hooks
  ...
init: (feed-init)
on_tick: (feed-tick)
root:                        # what's drawn where the load: stands
  - type: group
    id: tx_wtf_feed
    children:
      - include: component_out   # "Not signed in to <host>", and Sign in (nav.open: signin)
      - include: status_line
      - {type: group, id: v_feed, visible_when: ..., children: [{include: feed_view}]}
      - {type: group, id: v_post, visible_when: ..., children: [{include: post_view}]}
      ...
```

- **A controller per mount.** Every component runs its controller in its own mount: its own
  `ui.cmd`, `ui.busy`, `ui.screen` and Back stack, and its own view keys (`feed.*`, `post.*`,
  `cache.*`). All of them share the session through the `session` hole. The commands themselves
  are the views' libraries' (`signin-cmd`, `feed-cmd`, `profile-cmd`, `social-cmd`, `nav-cmd`), so
  nicotina's controller and a component's run the same code.
- **A component uses the host's session as it is,** resumes nothing, and waits for `session.state`
  to be `in` before it opens its first view (its `args.start`, else its home). It doesn't poll
  (below). `window` still starts nicotina's whole controller this way, with `nic-init-view NAME
  HOME ONLY`.
- **The views it doesn't show** (a post's author's profile, from the feed) are the host's: `go`
  writes `nav.open` in `--start`'s words (3.4).
- **The sign-in and the session stand alone** (N5a). `components/session.ari` and
  `components/signin.ari` import only the sign-in forms (`ui/signin.ari`), the request helpers
  (`ui/api.ari`, `components/api.ari`) and `site.ari`: no view, no controller, no `ui/app.ari`. So a
  host that mounts just those two gets no warning and is asked for no host verb it lacks (the
  `e2ee-*` verbs, which a host has only with `--e2ee-store`). The sign-in runs a small controller
  of its own over the forms' commands (`signin-cmd`, which nicotina's controller runs too). What
  follows a sign-in is a hook, `on-signed-in`: nicotina's loads its views, the component's shows
  who is signed in. A sign-out clears the host's notification feed only where nicotina posted to
  it (`ui.polls`).
- **The DMs stand alone too** (N5c). `components/dm.ari` imports only its views (`ui/dm.ari`), the
  text helpers (`ui/text.ari`: the layout functions every view shares), the sign-in's session
  functions (`ui/signin.ari`), the request helpers and the session, and runs a small controller of
  its own: the conversations once the session is in, a conversation (`ui.goto` `dm:ID`), sending,
  the keys' controls, and a new message in the conversation shown (the session's news queue) shown
  at once and read. The `e2ee-*` verbs are optional requirements: with `--e2ee-store` a host that
  mounts the session, sign-in and DMs loads with no warning; without, its `ari check` names each
  verb as one it lacks, nothing else, and an encrypted conversation stays locked and says why. (A
  fully quiet check without the store would need libcvc to let an optional requirement go
  unannounced.)
- **The feed and the profile stand alone too** (N5d). `components/feed.ari` imports its views
  (`ui/feed.ari`, `ui/card.ari`, and `ui/social.ari`'s new post and viewer); `components/profile.ari`
  imports `ui/home.ari` and `ui/card.ari`, and `ui/feed.ari` for its cards' commands (Like,
  Dislike, Repost), with `ui/social.ari`, whose `publish` those commands' Reply calls. Besides those, each imports only `site.ari`, `components/api.ari`,
  `components/session.ari`, `ui/api.ari`, `ui/text.ari`, `ui/signin.ari` and `ui/nav.ari`. What
  moved for it, with nicotina's behaviour unchanged:
  - `ui/nav.ari`, out of `ui/app.ari`: Back's stack, `go`, `nav-open`, `entry-start`, the links in a
    post's text (`open-link`), `component_out`, and `--start`'s words for every view but Mail's
    (`view-start-entry`; `ui/app.ari`'s `start-entry` adds Mail's). `show-entry` is a hook, as
    `on-signed-in` is: nicotina's (`ui/app.ari`) loads every view, a component's its own, with the
    loaders `feed-entry` (`ui/feed.ari`) and `profile-entry` (`ui/home.ari`) shared.
  - The views' commands, out of `ui/controller.ari`'s `nic-tick` into their libraries: `feed-cmd`
    (the feed, a post, a card's Like, Dislike and Repost, Delete, Reply), `profile-cmd` (the tabs,
    Follow, Message, Block, the content filter, the email code, the call rules), `social-cmd` (a new post, Attach, the
    viewer) and `nav-cmd` (a link, Copy link). `nic-tick` calls them as it calls `signin-cmd`.
  - `admin?` to `ui/api.ari`, and `profile-of` (an account as a profile and a person's card show
    it) to `ui/card.ari`.

  Each runs a small controller (`feed-init`, `feed-tick`; `profile-init`, `profile-tick`), modelled
  on the DMs': it opens its first view once the session is in (the feed, or your own profile), takes
  `ui.goto` and `ui.cmd goto` in `--start`'s words, and asks the host (`nav.open`) for a view it
  doesn't show. It follows the session's `gen` (signed out elsewhere: "Not signed in to ...") and
  its news: a notification about the post shown shows that post again; on your own profile, one
  about an account (a new follower) shows the card again. Their optional requirements are the host
  verbs the libraries call (`clipboard-set`, `file-pick`, `http-upload`, `file-forget`, `app-open`,
  `notify-read`, `notify-clear-all`) and `request.open`; a host without one gets that one line from
  `ari check` (in `ari` 4.0.11, `request.open`'s), nothing else. A guest (`session.state: guest`,
  3.7) still sees "Not signed in": the views' loaders use the signed-in routes, and in a guest
  session a 401 would read as an expired one. Guests come with N4b, which gives the loaders the
  public routes.
- **`window` still imports every view library** (`ui/views.ari`). Making it a thin `load:` of
  `nicotina.ari` was tried on `ari` 4.0.11 (N5d) and doesn't work: `nicotina.ari` mounts its own
  `components/session.ari` and resumes from `init:`, so over the host's session hole two sessions
  run on one subtree (two `GET /user/`, two live connections, every poll twice), and its menu bar
  and tray join the host's. A loader has no way to leave out a module's mount or its menus. It
  would work if `nicotina.ari`'s windows, without its session, menus and tray, were a module of
  their own that both `nicotina.ari` and `window` load.
- **A host mounts a component with `load:`. It doesn't `import:` one.** An import would merge
  the component's units and functions, and its state keys, into the host's scope, so a host's
  `ui.*` and the component's would be one. `api` is the exception (3.2).
- **What's new** is `session`'s (3.9, 3.10): it finds it on its live connection's events, and keeps
  the counts, the conversations and a queue of what's new for every view and the host. The bell is
  posted by the view that posts to it (nicotina), from that queue.

## 3. How a host mounts them

Every name in the host's state is the site's, so the raw state tree says what each subtree is
(3.6 spells the names). The host makes each hole's target first (3.1), then starts the session:
`session.cmd` set to `resume` (a session the host keeps for the site, if any), `adopt` (one the
host made, 3.8) or `guest` (3.7). `tests/host.ari` is a working example. One site:

```yaml
# a host's document
import: cvc://components/nicotina/api.ari     # only for its own calls (3.2)
windows:
  - load: cvc://components/nicotina/session.ari   # always walked: outside any tab (3.3)
    as: tx_wtf                                    # its state: includes.tx_wtf
    link:
      args:    {to: sites.tx_wtf, mode: ro}       # instance, user, start (3.1)
      session: {to: sessions.tx_wtf, mode: rw}    # the one session (3.2)
  - window: My app
    children:
      - type: tabs
        children:
          - tab: TX.WTF
            children:
              - load: cvc://components/nicotina/window.ari
                as: tx_wtf_window
                link:
                  session: {to: sessions.tx_wtf, mode: rw}
                  nav:     {to: nav.tx_wtf, mode: rw}       # open requests (3.4)
          - tab: Messages
            children:
              - text: ...                       # the host's own list: sessions.tx_wtf.dm.rows
              - load: cvc://components/nicotina/dm.ari
                as: tx_wtf_dm
                link:
                  session: {to: sessions.tx_wtf, mode: rw}
                  ui:      {to: ui.tx_wtf_dm, mode: rw}     # its view state and commands (3.1)
```

### 3.1 The link holes

Every component takes the same holes, so a host learns them once:

| Hole | Mode | What it is |
|---|---|---|
| `session` | rw | The one session (3.2). Required by every component but `session` itself, which writes it. |
| `args` | ro | `session` only: `instance` (the site's base URL), `user` (a username to fill in), `start` (the first view, today's `--start` grammar), `sites` (the Site combo's other sites, one a line). |
| `ui` | rw | Optional. The component's view state, and `ui.cmd`, the command it takes next. That's how a host's menu or button drives it (`(state-set "ui.tx_wtf_dm.cmd" "dms")`), as `main.ari`'s per-site menus drive `nicotina.ari` today. Without the hole the view state stays in the mount. |
| `nav` | rw | Optional. Open requests (3.4). |

**The host makes each hole's target first.** A write through a `link:` hole whose target doesn't
exist yet fails ("Cannot write through unresolvable transparent link", a `read_only_error`, on ari
4.0.9). So the host writes something under `sessions.tx_wtf` (its `site`, say) before the
component mounts. `main.ari` writes `slots.<i>.session.slot` as it opens a slot.

The commands are today's (`home`, `back`, `refresh`, `dms`, `dm-open`, `compose`, ...), each taken
by the component that owns it. Each component has its own `ui.busy`, so the feed can load while a
DM is sent.

### 3.2 One session

The `session` hole is one subtree, which `session` writes and the others read:

```
session.site         the site's base URL ("https://tx.wtf")
session.host         its host, for titles and menus ("tx.wtf")
session.origin       its origin, for the site's root-relative picture URLs
session.key          its key in a host's state (tx_wtf, 3.6)
session.cred         the credential the host keeps the token under ("txwtf.tx.wtf": site-cred)
session.state        boot | out | guest | in (3.7)
session.reason       why it's out: none, signed-out, expired, unreachable: ..., failed: HTTP n
session.gen          counts the changes of state, so a view can tell one happened
session.me.*         id, username, name, avatar_url, is_admin, email, email_verified: you, once in
session.site_info.*  name, tagline, version, logo (public /social/site-info)
session.caps.*       what the host can do, asked once (term, pics, media, rich, runs, notify, save ...)
session.cmd          site | site-info | resume | signin-done | adopt | guest | signed-out | expired |
                     signout: what the others, or the host, ask session to do (3.7, 3.8)
session.news.*       the poll for what's new: when next, the notifications seen
session.dm.unread    the conversations with a message not read here ("12;30"), and
session.dm.count     how many
session.dm.rows      the conversation list: id, peer, last message's time, encrypted, unread (N4)
```

As built (N3b, `share/nicotina/components/session.ari`): its functions (`ses-resume`,
`ses-account`, `ses-site-info`, `ses-out`, ...) do the work. Its own `on_tick:` runs
`session.cmd` for documents that only mount it. A document that also imports it, as `nicotina.ari`
does, calls them inside its own commands, so a command's requests stay its own: its buttons stay
busy and its spinner turns until they're done. The poll and the bell (`session.news`, the DM
counts) are still nicotina's controller's. They move into `session` with the `dm` component (N4),
because what they do on a click opens nicotina's views.

- **The token is never in it.** The host keeps it, as today. `session.cred` is only its name.
- **Signing in once.** `signin` signs in (`/user/login` with `capture_auth` under `session.cred`,
  then the emailed code, or the pairing code of 3.5), then sets `session.cmd` to `signin-done`.
  `session` reads `/user/` into `session.me` and sets `session.state` to `in`. Every other component
  waits for `in` and then makes its requests with `auth: session.cred`. They all use the one token
  the host holds, so there's no second login. A token kept from an earlier run
  (`--credential-store`) is found at start (`net-auth-has?`) and the session resumes, as it does
  today.
- **Signing out.** `session` posts `/user/logout`, drops the credential (`net-auth-forget`), clears
  `session.me` and sets `out`. Each component clears what it holds of the account (its caches,
  drafts, a conversation open) when `session.state` leaves `in`. A component that needs a session
  and has none shows "Signed out of `<host>`" and a **Sign in** button, which asks the host to show
  `signin` (`nav.open: signin`, 3.4).
- **One session a site.** A host that wants several sites mounts one `session` per site, each with
  its own subtree and `session.cred`. The components it mounts for a site link that site's subtree
  (3.6).
- **`api`** is the request layer, in functions that take the session subtree's path:
  `(nic-get S PATH)`, `(nic-get-query S PATH Q)`, `(nic-send S METHOD PATH BODY)`,
  `(nic-signed-in? S)`, `(nic-json R)`, `(nic-ok? R)`. Every function in `api.ari` is named
  `nic-...` and it keeps no state, so a host may import it to make TX.WTF calls of its own with the
  shared session. For example, a host could look up whether a name is a TX.WTF account
  (`GET /user/by-username/{name}`) before it offers that profile.

### 3.3 Where `session` is mounted

A mount that isn't drawn doesn't run (section 1). So `session` must be where the walk always
reaches it, outside any tab, collapsed group or closed window: at the top of `windows:`, as
`main.ari` places `nicotina.ari` today. It has no widgets, so it draws nothing there. The
components that are drawn can come and go with their tabs. `session` keeps the poll, the bell and
the DM count running while they're gone. A view that's mounted again reads what `session` and its
own state under `includes.<as>` kept.

### 3.4 Opening one view from another

A post's author opens a profile, a hashtag opens its feed, and Message on a profile opens a
conversation. Inside `window`, today's Back stack keeps doing that. Between components the host
mounted, the component writes the view it wants opened to its `nav` hole, in today's `--start`
grammar:

```
nav.open    post:ID | tag:NAME | user:ID | profile | dm:ID | dms | compose | signin | ...
nav.from    the component that asked (feed, profile, dm, ...)
```

The host reads `nav.open`, shows the view (it switches to its tab, say), hands it to the component
that shows it, and clears it. As built (N4.2), a host opens a component's view with that
component's `ui` hole: `ui.goto` in the same words, then `ui.cmd` set to `goto`
(`tests/host.ari` routes the feed's `user:2` to its profile component this way). A host that doesn't link `nav` gets the behaviour inside the component:
`feed` opens a post in place, and asks for what it doesn't hold (a profile, a DM) through the
`window` component if the host mounted one, or does nothing.

### 3.5 Signing in with a pairing code

**Why.** A terminal, above all one over SSH, has no browser to send a sign-in to. A password works
there, but not for everyone. A federated user (one who signs in "with your home instance", from
another site in the ring) has no password at this site. And a password typed into a shared machine
is the weakest way in. The roadmap's answer for the terminal (L7, M1) is a pairing code, OAuth's
device grant (RFC 8628):

1. `signin` asks the site for a code. It shows an address and the code (`Visit
   https://tx.wtf/oauth/device and enter WDJB-MJHT`), and where the host draws pictures, a QR code
   of the address.
2. You open the address on any device with a browser, your phone say, sign in there as you always
   do (password and emailed code, or your home instance), and approve "nicotina".
3. `signin` has been polling the site. Once you approve, the host gets OpenID Connect tokens and
   keeps them as `<cred>.oidc`. The document never sees them.
4. `signin` posts `/user/login/oidc` with `auth: <cred>.oidc` and `capture_auth` under
   `session.cred`. TX.WTF trades the access token, which carries its `txwtf.api` scope, for an
   ordinary TX.WTF session, the same kind a password sign-in gives. From there everything in 3.2
   is unchanged.

**What exists.**

- libcvc: `oidc-sign-in` with `flow: device`, the token `oidc.device`, and the tokens kept in the
  credential store (transfix/libcvc#916, merged 2026-10-31).
- txwtf: `/oauth/device_authorization`, the device pages, the device grant at `/oauth/token`, and
  `POST /user/login/oidc` (atx-crypto-club/txwtf#315, merged 2026-11-07). Federated users join the
  default group, so their sessions can use the API (atx-crypto-club/txwtf#318).

**What's missing,** checked 2026-11-26 against tx.wtf, dev.tx.wtf and social.sublevels.net:

1. **The sites run txwtf 0.4.0** (their `/social/site-info`). Their discovery documents
   (`/.well-known/openid-configuration`) list no `device_authorization_endpoint`, and only the
   `authorization_code` and `refresh_token` grants. Each site needs a txwtf with #315. That should
   be 0.5.0 (published 2026-11-15), but I haven't checked that 0.5.0 carries it.
2. **No site has a nicotina client.** Each needs a public, first-party client with the device grant
   and the `txwtf.api` scope, made on the site's server: `txwtf register-oidc-client --name nicotina
   --public --first-party --device-grant --redirect-uri http://127.0.0.1/callback --redirect-uri
   https://<site>/apps/nicotina/ --scopes "openid profile offline_access txwtf.api"` (txwtf TODO
   item 8). Discovery advertises the device grant once a client allows it.
3. **nicotina has to know each site's client id.** If `register-oidc-client` can be given the id,
   use `nicotina` at every site. If not, a table in `site.ari` (or the launcher's `--oidc-client
   ISSUER=ID`) holds them. I haven't checked which.
4. **nicotina's side** is step N6.

Items 1 and 2 are deploys to production sites, so they're Joe's call (CD-5). Until a site has both,
`signin` there shows the password form alone, as today. A host without `oidc.device` does the same.

### 3.6 Several sites at once

A host can be signed in to several TX.WTF sites at once, with one or more views on each. It mounts
one `session` per site, and each view links the subtree of the site it shows.

**Names.** Everything the host keeps for a site is named by the site's **key**: its host in lower
case, with every character that isn't a letter or a digit made `_`, and the port when it has one.
`site.ari` gains `(site-key URL)` for it.

| Site | Key | Its session | Its mounts |
|---|---|---|---|
| `https://tx.wtf` | `tx_wtf` | `sessions.tx_wtf` | `tx_wtf`, `tx_wtf_feed`, `tx_wtf_dm` |
| `https://social.sublevels.net` | `social_sublevels_net` | `sessions.social_sublevels_net` | `social_sublevels_net`, ... |
| `http://127.0.0.1:8000` (a test stub) | `127_0_0_1_8000` | `sessions.127_0_0_1_8000` | ... |

The credential keeps its name, `txwtf.<host>` (`site-cred`). Two hosts that come to one key
(`a-b.com` and `a.b.com`) are told apart by `_2`, as the loader tells apart two mounts of one name.

**Two sites, a feed each, and one list of their conversations:**

```yaml
windows:
  - load: cvc://components/nicotina/session.ari
    as: tx_wtf
    link: {args: {to: sites.tx_wtf, mode: ro}, session: {to: sessions.tx_wtf, mode: rw}}
  - load: cvc://components/nicotina/session.ari
    as: social_sublevels_net
    link: {args: {to: sites.social_sublevels_net, mode: ro},
           session: {to: sessions.social_sublevels_net, mode: rw}}
  - window: Feeds
    children:
      - type: group                      # side by side
        layout: {kind: horizontal}
        children:
          - load: cvc://components/nicotina/feed.ari
            as: tx_wtf_feed
            link: {session: {to: sessions.tx_wtf, mode: rw}, nav: {to: nav.tx_wtf, mode: rw}}
          - load: cvc://components/nicotina/feed.ari
            as: social_sublevels_net_feed
            link: {session: {to: sessions.social_sublevels_net, mode: rw},
                   nav: {to: nav.social_sublevels_net, mode: rw}}
  - window: Messages
    children:
      - text: ...    # the host's list: sessions.tx_wtf.dm.rows and sessions.social_sublevels_net.dm.rows,
                     # each row badged with its site
```

- **Each session is its own:** its sign-in, its token, its poll, its notifications. Each posts to
  the host's one notification feed, named by its site, as nicotina's copies do today.
- **One account a site.** The credential is named by the site's host, so a host can't be signed
  in to two accounts on one site at once. That's nicotina's rule today.
- **Which site a request came from:** `nav.open` says what to open, not where. The host gives
  each site's views their own `nav` hole (`nav.tx_wtf`), so it knows. A merged list badges each
  row with its site.
- **Several views on one site** link the same `sessions.<key>`, as the one-site example does.
- **Every `session` mount is outside tabs** (3.3), one for each site.

**A fixed list of sites, or one that grows.** A host that knows its sites writes one `load:` for
each, as above. A host where the user adds sites while it runs (nicotina's Site combo, its
**Sign in to another site**) needs one more generic libcvc feature, because `repeat:` names its
instances by number only (`{i}`):

- **L27 (libcvc, transfix/libcvc#1585, open):** a repeated `load:` over the children of a state key, with `{key}`, each child's
  name, filled in wherever `{i}` is: `as:`, the `link:` targets and `name:`. Then
  `repeat: {children: sites}` with `as: "{key}"` and `session: {to: "sessions.{key}"}` mounts one
  session for each child of `sites`, each named by its site. ARIADNE_SHELL.md's `mounts:` names its
  entries by key already, but gives them no link holes (4.2: "a later version may take `link:`
  ... per entry"). Either one would do. L27 is the smaller.
- **Until L27,** `main.ari` keeps its numbered slots (`slots.<i>`). It also writes `slot_of.<key>`
  (`slot_of.tx_wtf: 0`), so the raw state tree says which slot is which site.

### 3.7 Guests: browsing without signing in

A guest reads a site's public posts and media and can't do anything that needs an account. It's a
state of `session`: `session.state` is `guest` (alongside `boot`, `out` and `in`),
with no credential and no `session.me`.

- **What a guest sees:** the public feed, a post with its replies, hashtags and their feeds, search,
  pictures and video, and the site's own page. These calls use txwtf's public routes, which
  tx.wtf's 0.4.0 already answers without a session (checked 2026-11-26):

  | Route | Without a session |
  |---|---|
  | `GET /social/timeline/public/feed` | 200 |
  | `GET /social/posts/{id}/public`, `/social/posts/{id}/replies/public` | 200 |
  | `GET /social/tags`, `/search/search` | 200 |
  | `GET /social/site-info` | 200 |
  | `GET /social/timeline/public`, `/social/posts/{id}` (what nicotina signed in calls) | 401 |
  | `GET /user/profile/{id}` | 401 |

- **What a guest can't do:** like, repost, reply, post, follow, DMs, notifications, mail, admin.
  Where a signed-in client shows one of those buttons, a guest sees **Sign in to like** (and so on),
  which sets `nav.open: signin` (3.4).
- **Starting as a guest:** the sign-in form gets **Browse as a guest**, and a host can start a
  session there (`args.start: guest`). Signing in from a guest session keeps the view you were on.
- **Missing in txwtf** (so it isn't nicotina's to build):
  - a public profile route, a `/public` variant of `/user/profile/{id}` that leaves out what only
    followers may see. Until it exists, a guest's author name opens nothing;
  - an instance setting that turns guest browsing off (`allow_anonymous_browsing`, say). Nothing
    like it exists today; the public routes are always open.
- **The same guest everywhere.** The sublevels app's guests (3.8) are guests on the hub, in a
  conference room, and on TX.WTF at once, so a guest here is just `session` with no credential.

### 3.8 One identity with the host app

nicotina signs in to TX.WTF and nothing else. A host whose own identity spans more services than
TX.WTF, such as the sublevels app (TX.WTF, a conference room on arisrvx, an NMDC hub), signs in once
for all of them. It hands nicotina's components the TX.WTF part, so they never ask again:

- **Adopting a session.** The host signs in by any route its design picks. It ends with a TX.WTF
  session token kept by the host under `session.cred`, for example from `/user/login/oidc` with an
  OIDC token the host already holds. Then it sets `session.cmd` to `adopt`. `session` checks the
  credential (`net-auth-has?`), reads `/user/` into `session.me`, and goes to `in`, as its resume
  does today. `signin` isn't mounted at all.
- **Guests:** a host with no TX.WTF credential sets `session.cmd` to `guest` (3.7).
- **Signing out:** `session.cmd: signout` signs out of TX.WTF only. A host that wants one sign-out
  for everything does its own and then sends that.
- **What nicotina doesn't do:** link a TX.WTF account to a hub nick or a conference identity, or
  know that arisrv exists. That's the host's design. For the sublevels app it belongs in
  cy-pca/sublevels (its roadmap already says "Identity is TX.WTF's") and in txwtf, not here.

### 3.9 Live updates, and the bar's live icon

What's new comes over a WebSocket, not by asking every 30 s (Joe, 2026-11-28: "don't poll if you
don't have to. Lean on websocket updates").

- **One socket a session.** While `session.state` is `in` or `guest-in`, `session` opens txwtf's
  `/ws/events` for two of this user's channels:
  - `notifications.user.<id>`, for what's new. txwtf sends a new DM there too, as a
    `direct_message` notification, plaintext or encrypted;
  - `events.user.<id>`, for what txwtf sends this user alone: its call events (`call.ringing`,
    `call.updated`, ...), among others.
  The handshake carries a single-use ticket from `POST /ws/ticket` (30 s, txwtf's T6), never the
  session's token: libcvc refuses a credential in a URL, and a ticket is what a browser can send.
- **An event** is a frame with an `event_type`. That's txwtf's `TxEvent.to_dict()`, which has no
  `type` key; a frame with `type` `"event"`, as tests/stub_txwtf.py's were before, counts too.
  Before this, only `type` counted, so no event from a real txwtf ever did.
- **Every event is kept,** the newest 16, in `session.live_events`. `live_events.<seq mod 16>` is
  `{seq, type, channel, data}`, where `type` is txwtf's `event_type`, and `live_events.seq` counts
  them. A view (C3's calls) reads those past the last seq it took. A sign-out clears them; the seq
  goes on.
- **What an event does.** One on the notifications channel counts on `session.news.kick`. nicotina
  looks at what's new once per kick, with the same requests the 30 s poll made: the unread count,
  the new notifications into the host's bell, the conversations with a new message. One on
  `events.user.<id>` doesn't. Connecting, or connecting again after a drop, counts once too, for
  what came meanwhile.
- **When it can't.** `session.live` says how it is: `connecting`, `on`, `down` (lost; tried again
  after a wait that doubles, 2 s to 60 s, on a new ticket) or `none`. `none` means the host has no
  `ws-open`, or the site has no `/ws/ticket`, as txwtf 0.4.0's sites don't. Only then does
  nicotina ask every 30 s. A ticket refused with 401 means the session itself ended: out, expired.
- **The icon.** The bar's tray has a live icon (`network`, drawn ⇅ in a terminal):
  - with no badge while every site signed in to is live;
  - with a badge counting the sites that aren't (`!` for nicotina run alone);
  - its menu says each site's state in words (`session.live_words`: "tx.wtf: live",
    "...: not live, trying again in 4 s", "...: not live, asked every 30 s").
- **A host** reads `session.live` and `session.news.kick` the same way. Its own views see an event
  as soon as `session` does.
- **The traffic channel.** The same socket holds txwtf's `traffic.live` while a view wants it: the
  view sets `session.traffic.want` to `1`, and `session` sends `subscribe` once the socket is on
  (again after each reconnect) and `unsubscribe` once the view clears it. Each push (`GET
  /admin/traffic/live`'s figures, every 10 s) lands in `session.traffic.data` as JSON text, with
  `session.traffic.seq` counting them. `session.traffic.sub` says `asked`, `on` or `refused`; `why`
  is `permission` when txwtf took the channel away for want of `StatsTrafficView`, `not allowed`
  when it refused the subscribe; `session.traffic.gen` counts pushes and refusals both. nicotina's
  Admin Traffic part uses it and asks the GET itself only when no push came for 15 s.

### 3.10 What's new, for any host

`session` finds what's new itself, on each event of its live connection (3.9), or every 30 s
without one, while in, and keeps it for every view and the host:

| Key | What |
|---|---|
| `session.alerts.count` | the unread notifications |
| `session.dm.rows` | the conversations: `id`, `peer_id`, `last_message_at`, `encrypted`, `unread` (`dm.n` of them), for a host's own list |
| `session.dm.unread`, `session.dm.count` | the conversations with a message not read here (`"12;30"`), and how many |
| `session.news.items`, `session.news.seq` | a queue, JSON text, the newest 50: `{seq, kind: alert, id, text, related_type, related_id}` or `{seq, kind: dm, conversation, encrypted, sender_id, text}` |

- **`session` posts nothing to the host's bell.** What a click on an entry opens is a view's. A view
  that posts (nicotina: `ui.polls`) takes the items after the last it took (`ui.news_seq`), with the
  click programs it always had. The conversation it shows takes a new message at once instead, and
  reads it. A host with no nicotina copy reads the same queue for its own bell, or its own list.
- Its first look at the conversations is where each one is, and makes nothing new. It comes before
  `session.state` is `in`, so before any view's own first look: a message that comes after that
  view's list was read is new, never taken as where its conversation already was.
- A program reads the queue with `json-parse`: a subtree, read back by a program, is nothing, so
  state keeps lists as trees for binds (`dm.rows`) and as JSON for programs (`news.items`).
- The views' own refresh after something they did (the unread count after the Alerts view, say)
  stays theirs.

### 3.11 Sign-in events: the contract for an outer app

An app that mounts nicotina's session and sign-in (the sublevels app does) learns of a sign-in, a
sign-out and a switch of account from one place, `sessions.<key>.event`, which `session` writes
(Joe, 2026-11-30, through the sublevels session: "option 1"):

| Key | What |
|---|---|
| `event.kind` | `signed_in` (a sign-in, on the form or a session the host made and handed over with `adopt`), `restored` (a session the host kept, resumed), `switched` (a sign-in as another account than the last one signed in here), `signed_out`, `expired` (the site refused the token), `guest_in` (the site's own guest, 3.13) |
| `event.user` | the account's username (for `expired` of a session never signed in this run, "") |
| `event.host` | the site's host |
| `event.seq` | one more for each event, written last: **the key a host watches** |

- A host keeps the last `seq` it saw and, when `event.seq` is past it, reads `kind`, `user` and
  `host`. `tests/events_test.ari` is such a host: it mounts only the session and the sign-in,
  reacts to the event alone, and sees each kind in order.
- `session.state`, `session.reason` and `session.gen` stay readable, as they always were, but they
  aren't the contract: they say where the session is, not what just happened, and their values may
  change. An outer app reacts to `event`.
- A resume that finds nothing kept is no event: nothing happened.
- **Open, not built (option 2):** letting an outer app replace what the sign-in does after a
  sign-in by naming an action in a mount argument (`on_signed_in: "<app>.<verb>"`). The ROADMAP's
  open questions keep it.

### 3.12 nicotina as an application of libcvc's shell

A page or an app may run nicotina whole, beside its own app, as two applications of libcvc's
shell (`cvc://components/shell.ari`). Thistledown's web client does this: the sublevels hub app
and nicotina are sibling applications, and you sign in to TX.WTF once (Joe, 2026-12-02;
cy-pca/sublevels#122 and #123). Neither app mounts the other.

- **The catalog entry** is `main.ari`: `{"slug": "nicotina", "doc": "nicotina/main.ari", ...}`,
  with `credential_store`, `net_policy` and `e2ee_store` if the host keeps them.
- **Its site.** Until a libcvc release passes a catalog application its argv (libcvc's SH14 and
  SH15, after 4.0.11), main.ari gets no arguments. A loaded or mounted document's `args:` defaults
  aren't applied either; a later libcvc (transfix/libcvc#1715) publishes those defaults instead.
  So when no argv reaches it, main.ari takes each argument from `shell_entry.json` beside it,
  even over published defaults, and its defaults for the rest. It keeps the result in
  `main_args.*`, which its site copies link as their `args`, and never writes `args.*`, which may
  be read-only:

  ```json
  {"instance": "https://thistledown.sublevels.net"}
  ```

  `sites`, `start` and `user` may be there too. A page writes the file into the nicotina it stages
  and lists it in `preload`. A host may load the file after main.ari's `init:` runs: natively, the
  load is a thread of its own, and in a browser page built with threads it always comes later.
  main.ari then starts in `on_ready:` (libcvc 4.0.25), when the file is in. Until then it opens no
  site. Run with arguments (bin/nicotina, a page's `--instance {origin}`),
  main.ari ignores the file. No wrapper document is needed: a document that `load:`s main.ari
  warns that its `args:` are ignored.
- **One sign-in.** Every catalog application runs as the shell's `local` principal (libcvc's
  ARIADNE_SHELL.md 4.12), so they share the host's credentials and end-to-end keys. nicotina
  keeps a site's session as `txwtf.<host>` (3.6; `:` and other characters a name can't hold
  become `-`, so `localhost:8765` is `txwtf.localhost-8765`). An app that makes its requests with
  that name is signed in as you are in nicotina. A document opened from a link runs as its own
  principal and shares nothing.
- **Hearing about sign-ins.** The two apps share no state. An app that wants 3.11's events mounts
  its own `components/session.ari` for the site and reads its own `sessions.<key>.event`. Its
  session watches the shared credential (N7b; `net-auth-has?`, local, each frame). When the
  credential appears it asks the site who you are once and writes `signed_in`, or `switched` for
  another account. When the credential goes, it writes `signed_out`. The shell's `shares:` is for
  the shell's own settings, not one app's state, and libcvc 4.0.11 has none.
- **Limits on libcvc 4.0.11.** Its only verb about a credential is `net-auth-has?`, so a peer
  sees a credential come and go, nothing more. It can't tell an expired token from a sign-out:
  nicotina forgets a refused token, and the peer sees it go (`signed_out`). Signing in as another
  account goes through a sign-out in nicotina, so a peer sees the old one go and the new one
  come (`switched`). `tests/peer_events_test.ari` is such a peer.
- **The browser.** arigl-web 4.0.11 has no `--shell`, but it runs the shell when the page's
  `src` is libcvc's `shell.ari` staged as a file, with `args: ["--catalog", "apps.json", "--open",
  "nicotina,..."]`, and `preload` naming the catalog and every document its applications use. In
  that page nicotina runs as it does natively: its window, its site's menu in the shell's bar, its
  tray icons in the shell's tray, and no warnings (S0, 2026-12-02). From libcvc 4.0.14 (SH19) the
  shell's bar is Apps, Settings, Help, Windows, and nicotina's menu is Apps > nicotina. main.ari's
  Sites menu has `role: app`, so its items come first, straight in it (Sign in to another site,
  Sign out of every site), then each site's submenu, then the shell's commands for nicotina; its
  own Quit hides while mounted (`ariadne.mounted`), the shell's Quit nicotina doing the same.
  Alone, Sites is the bar's menu as before (`tests/shell.sh` step 4). `tests/web_smoke.py` checks
  it in headless Chromium: such a page at the stub's origin, a sign-in on nicotina's form, nicotina's
  feed, and a second application answered as the same account (CI's `web` job).

### 3.13 The site's own guest: a TX.WTF guest by the device key

A host app may want a visitor's DMs without an account: the sublevels app's guests, with TX.WTF
conversations of their own (sublevels' docs/CLIENT_DMS.md, DM3c). TX.WTF signs in such a guest
by a challenge the device's key signs (`POST /guest/challenge`, then `POST /guest/login`, since
TX.WTF 0.7.2). The same key is always the same guest, until it has been idle for TX.WTF's
`guests.idle_days`. `session.cmd` `guest-account` does it, on a host with libcvc 4.0.17's
`device-sign-challenge`.

- **What's signed.** TX.WTF's bytes, `"txwtf-guest-v1\0" + issuer + "\0" + challenge`, signed with
  the host's device key for the issuer, the URL TX.WTF checks the signature with: OIDC
  discovery's `issuer`, `https://<its local domain>`. Deriving the key for the issuer means a site
  keeps one guest whatever URL reached it.
- **Only for the site itself.** It signs only for an issuer whose host is the site's own, or
  `localhost` for a loopback site (127.0.0.1, ::1, localhost). So a discovery document never
  picks which site's guest key the page signs for. It signs over https, or to a loopback site
  only. A host without the verb signs nothing. Each refusal is a line in `session.guest_error`,
  and the state stays as it was.
- **Its own credential.** The token is kept under `session.guest_cred`, `txwtf-guest.<host>`,
  never under the account's `txwtf.<host>`. So an app beside this one that shares the account's
  credential (a shell's nicotina, 3.12) never sees a guest as signed in. While the guest is in,
  `session.auth` names it, and `api.ari`'s calls (`nic-get`, `nic-send`) carry it. A sign-in
  captures into, and the watch looks at, `session.cred` alone. The token is never in state.
- **While in.**
  - `session.state` is `guest-in`, `me.is_guest` is `"1"`, and the event is `guest_in` (3.11).
  - The live connection (3.9) and the conversations' news (3.10) run as for an account. The
    notifications don't: they aren't a guest's route.
  - TX.WTF refuses a guest the routes that aren't a guest's (a 403), which isn't an ended session.
  - A guest's session lasts 24 hours, so the session signs in again (the same guest) after 23,
    or on a 401.
- **Ended.** A sign-out logs the guest out and forgets its credential. A sign-in to an account
  (the form, `adopt`, or a sibling app's) replaces the guest and forgets its credential. Merging a
  guest's conversations into the account isn't done: TX.WTF's `/guest/merge` takes the guest's
  token in a body, which a document never holds.
- **Tested** in `tests/session_test.ari`, against `tests/stub_txwtf.py`, which checks the
  Ed25519 signature as TX.WTF does:
  - an issuer on another host refused, with nothing signed or bound;
  - the site's own guest signed in, under its own credential, with no token in state;
  - a 403 not an ended session;
  - the same device, the same guest;
  - an account replacing it.

### 3.14 Calls: one controller, mounted per session

`components/calls.ari` is TX.WTF's call signalling (its C1: `/calls`, the call events, the call
key set) driving libcvc's call components (`cvc://components/call.ari`, libcvc 4.0.21: the
incoming-call dialog and the call window). It's nicotina's only calls controller: nicotina.ari
mounts it as the instance `callctl`, and the sublevels app mounts it for its user list's Call
(sublevels' calls-c3c4-design.md §3.2).

- **How it mounts.** Like call.ari, it isn't a `load:` module: a host imports it, and its
  functions work in the host's own state, under names the host picks. So nicotina's tree keeps
  `callctl.*`, `callin.*` and `callon.*`, and a host with two sites mounts two instances side by
  side.
  - **import:** `components/calls.ari` (it imports `call.ari`, `api.ari`, `session.ari`'s
    functions and `site.ari`).
  - **init:** `(calls-init C (dict ...))` for each instance C. Every key is optional and
    defaults to nicotina's:
    - `session`: the session's state, components/session.ari's, linked (`"session"`);
    - `in`, `on`: `call_incoming`'s and `call_window`'s ids, the state each keeps (`"callin"`,
      `"callon"`). The window is shown by `tree.<on>_window.open`;
    - `ui`: where the status line goes, `UI.msg` and `UI.err` (`"ui"`);
    - `missed`: where a conversation's missed calls are kept, `MISSED.<conv>`, lines of
      "Missed call from X" (`"dm.missed"`). Clearing them at sign-out is the host's job;
      nicotina does it;
    - `shown`, `lines`: the conversation shown (its id) and its rows, which a missed call joins at
      once (`"dm.conv.id"`, `"dm.lines"`; `""` for none).
  - **windows:** `- include: call_incoming` with `args: {id: IN, title: ...}`, and
    `- include: call_window` with `args: {id: ON, title: ...}`.
  - **on_tick:** `(calls-tick C)`. What the call's events and windows ask for (accept, decline,
    hang up, a lost link, the caller's name) waits in `C.todo`: `(calls-next C)` takes the next,
    and `(calls-cmd C CMD)` runs it when the host is free (nicotina runs it as `ui.cmd`), or
    `(calls-run C)` runs the next one at once.
  - **requires:** `relay-open`, `relay-device-key`, `room-roster` and call.ari's media verbs,
    each optional (`relay-close`, the `stream-*` verbs, `stream_view`, `audio-tone`,
    `audio-tone-stop`), as nicotina.ari lists them. Without `relay-open` and `relay-device-key`
    a host has no calls.
- **What the host needs.** A session (3.2) whose live connection (3.9) holds `events.user.<id>`
  (nicotina #91): the call events come in `S.live_events`. A guest in (3.13, `guest-in`) calls
  and is called with its own credential (`api.ari`'s `nic-auth`).
- **Its own status line, and nothing of nicotina's controller.** A request that fails says why on
  `UI.msg`, in the words nicotina's `act-failed` uses. A 401 says "Your session has ended: sign
  in again." and stops there: the component calls none of a host's sign-out handling (nicotina's
  `session-over`). The session sees the ended session on its next look, and the host follows it,
  as nicotina's sign-in does.
- **Cheap each frame.** `calls-tick` runs inside the host's step budget; in a shell, a mounted
  app's own budget. So it reads its config once, drains the events only when `S.live_events.seq`
  has moved, and looks at the dialog's choice and the window's end only in the role that has
  them. A tick cut short by the budget would run no command at all. `tests/calls_tick_test.ari`
  holds it there: eight idle ticks must fit in one test program's step cap.
- **Calling.**
  - `(calls-start C CONV VIDEO CALLEE GROUP)`: a call in conversation CONV. This is the path
    nicotina's conversation view uses, CALLEE being the person's name or the group's.
  - `(calls-want C "call ID")` or `"video ID"`: a call to TX.WTF user ID. It opens the 1:1 first
    (`POST /social/dm/conversations?other_user_id=ID`, which finds the one there is), with their
    name from their profile. This is the path a user list uses.
  - `(calls-config C)` says whether the site has calls (`GET /calls/config`, once a site).
- **Being called, joining, ending.** These are C3's, unchanged: the dialog, the warning when
  someone you blocked is in the call, accept with this device's key, the call key set and the
  site's own issuer, one rejoin on a lost link, answered elsewhere, missed. README's Calls has
  the details.
- **Tested** with arigl:
  - `tests/calls_test.ari`: nicotina, its one instance, against `tests/stub_txwtf.py`'s call
    routes and events;
  - `tests/calls_two_test.ari`: two instances on two sessions at two stubs, each with its own
    dialog, window, status line and state, and a call by user id.

## 4. What a host gets, and what it doesn't

- **It gets** the views where it puts them, its own sign-in once for all of them, the published
  rows (`session.dm.rows`, `session.alerts`), the commands (`ui.cmd`) and the open requests
  (`nav.open`).
- **It doesn't get** the token or the keys (they're the host's, as in nicotina), nicotina's menus
  (a mounted component without a `menubar:` adds none: the host's menus send its commands), or
  nicotina's tray. `session` posts TX.WTF's notifications and new DMs to the host's one
  notification feed, named by the site, so the host's bell shows them. A host that wants nicotina's
  mail icon draws its own `tray_icon:` from `session.dm.unread`, as `main.ari` does.

### 4.1 Encrypted DMs in every client

The goal is an encrypted conversation readable and writable from every client that has the
`e2ee-*` verbs. That means several sites in one app, two apps on one machine, the browser, and a
phone beside a desktop. Today's pieces, read in libcvc master, nicotina and txwtf 0.6.0:

- **The key store** (`--e2ee-store`, libcvc `cvc::net::E2eeStore`) is one JSON file. It holds
  any number of *handles*, each with its own identity and its sessions by conversation. Every
  verb names the handle it acts on. nicotina's handle is `txwtf.<host>.<user id>`.
- **It is locked to one store object:** an exclusive lock on `<file>.lock`, held while the store
  is open. A second process gets "the E2EE store ... is in use by another process", and so does a
  second app in the same process. Inside one app, every document and mount shares the one store.
- **TX.WTF keeps one identity per account, not per device.** The server keeps one identity row
  per user. Publishing a different one wipes that user's signed prekey and one-time prekeys. A
  message carries one wrapped key per recipient *user*, and its sessions are keyed by conversation
  only. txwtf's own docs list "per-device identity, no automatic multi-device restore" as a known
  limit.
- **The backup** (`/e2ee/backup`, Argon2id) carries the identity and the signed prekey. It doesn't
  carry the sessions. Two clients restored from one backup share an identity, but each has its own
  ratchet: whichever opens a message first advances, and the other can't read it.
- **The browser has no store yet.** libsodium builds for wasm, but the store refuses to open
  there. A ratchet kept only in memory would die with the page and break the peer's
  (libcvc `docs/E2EE.md`). The next step there is a store on IndexedDB (IDBFS), synced after every
  write.

So, case by case:

| Case | Today | What it needs |
|---|---|---|
| Several sites and accounts in one app | **Works, tested (N4.3c):** one store, a handle per site and account. `tests/e2ee.sh` opens a second site's conversation from the same store (two handles), opens both sites' messages at once in one app (`tests/host_two_dm.ari`), and makes a round trip with e2ee.js on each site | One fix (N3): the handle is cut at 64 characters, so a host name longer than about 48 drops the user id, and two accounts there would share a handle. Hash a long host instead, and put the scheme in. |
| The sublevels app mounting `dm` | **Works:** the components share the app's store | Nothing: they're one app, so one store and one principal (SH11 keeps it so) |
| nicotina and the sublevels app running at once | **One of them holds the store** | Both must use the **same** store file. If each made its own, each would publish its own identity for the account, wiping the other's prekeys, which TX.WTF's one identity per account can't survive. The app that opens second sees the store in use, and its DMs say so. A store broker (one process holding the lock, the others asking it) would lift this. It's a libcvc feature, not designed. |
| The browser (arigl-web) | **No encrypted DMs** | libcvc: the IDBFS store, and a lock across tabs (Web Locks). Even then, the page and a native app are two copies of one identity, with the same problem as the backup above. |
| A phone and a desktop, or the browser and a native app | **One device holds the account's DMs** | **Multi-device E2EE in TX.WTF**, below |

**Multi-device E2EE** is the change that makes "every client that supports it" true. Nothing
plans it today: not txwtf, not libcvc, not any tracker. It's what Signal calls Sesame: each
device has its own keys, and a sender encrypts to every device of the recipient and to its own
other devices.

- **txwtf:**
  - a device id on the identity and prekey rows (unique on user and device, not user);
  - `GET /e2ee/keys/{user}` returning every device's bundle;
  - a wrapped key per (recipient, device), the sender's own other devices included;
  - a device list with revocation;
  - publishing one device's keys stops wiping the others'.
- **txwtf's web app (`e2ee.js`):** a store keyed by user and device, sessions by conversation and
  peer device, and a send that seals for each device. A new algorithm version (`dr-v2`) keeps
  today's clients reading.
- **libcvc:** a device id per handle, sessions by (conversation, peer, peer device), and seal
  verbs that take a list of bundles and return a list of wrapped keys.
- **nicotina:** its `dm` component seals with the new verbs where the host has them, and lists the
  account's devices beside the key controls. Today's single-device path stays for hosts without
  them.

That is a protocol change in txwtf first. nicotina's part is the last step (N8, section 6), and
it's CD-8.

## 5. Packages and where the files go

In the repository, the components go in `share/nicotina/components/`, beside the app's documents,
and the libraries they import in `share/nicotina/ui/` and `share/nicotina/site.ari`.
`nicotina.ari` imports and loads them by relative path (`components/session.ari`). A relative path
works the same from a checkout, from an install, and from the browser pages, which load the
documents over https from beside the page (`deploy/cyberpcangel/stage.sh` copies
`share/nicotina/` whole).

Two cvcpkg recipes, in this repository's `recipes/` (as cy-pca/sublevels keeps its own), both
documents only and one build for every platform:

| Package | Installs | Depends on |
|---|---|---|
| `nicotina-components` | `share/nicotina/components/*.ari`, `share/nicotina/ui/*.ari` and `share/nicotina/site.ari`; and for each component, a one-line shim `share/libcvc/ariadne/components/nicotina/<name>.ari` (`import:` of the real file, or a `load:` passing its holes on: settled in N5), so `cvc://components/nicotina/<name>.ari` resolves in any stock host installed in the same prefix with no flag | `ari` or `arigl` at the `min_libcvc` the components declare (runtime) |
| `nicotina` | `share/nicotina/main.ari`, `nicotina.ari`, `fleet.policy`, `bin/nicotina`, `bin/nicotina.cmd` | `nicotina-components` (the same version), `ari`, `arigl` |

- `nicotina-components` names no app. It ships no launcher and no `fleet.policy`. The host app
  passes its own `--net-allow` or `--net-policy`, `--credential-store` and `--e2ee-store`.
- A host in the browser can't resolve `cvc://components/nicotina/` (a page's wasm build carries only
  libcvc's own components). It loads the components by https URL from a site that serves them, for
  example a TX.WTF instance's `/apps/nicotina/components/`, or stages its own copy beside its page.
- Publishing is Joe's call: the versions, the cvcpkg organisation (cy-pca, as sublevels), and a
  publish workflow like cy-pca/sublevels' `publish-sublevels.yml`.
- **As built (N5):** `recipes/nicotina-components` and `recipes/nicotina`, version 0.0.1, `source:
  vendored`. The `cvc://` copies under `share/libcvc/ariadne/components/nicotina/` are whole copies
  of the components, their imports rewritten to point back at `share/nicotina/` (a mounted
  document needs its own `init:`, `on_tick:` and `root:`, which a one-line `import:` wouldn't carry).
  CI's `packages` job builds both into a prefix of packaged hosts, packs both, and runs
  `ci/check-packages.sh`: the components by `cvc://` with no `--component-path` (`tests/host_cvc.ari`,
  no warning given `--e2ee-store`), and the installed app and launcher. `publish-nicotina.yml`
  (dispatch, main only) packs, checks, publishes both to cy-pca and installs from cvcpkg.org.

## 6. The work, in pull requests

Each step is one pull request with tests. nicotina behaves the same at every step.

| Step | What | Tests |
|---|---|---|
| N1 | This note | none |
| N2 | **The logic as functions.** The 288 `defun`s move out of `on_tick:` into `functions:` in the files that will be the components. Each free variable a body reads (`WIDE`, `CARD`, `PAGE`, `MAILPAGE`, `cmd`, `NO` ...) becomes a parameter or a function. `on_tick:` keeps only the dispatch. No state key changes. | run.sh, local.sh and e2ee.sh unchanged and passing; `ari validate` on every file. A frame-time check: the functions are a prelude to every program (ARIADNE.md §6.6), so each `on:` pays for them. Measure, and split the prelude per component if it costs too much. |
| N3 | **One session.** The keys of 3.2 (`app.base`, `app.cred`, `me.*`, `site_info.*`, `news.*`, the DM unread counts, the host's capabilities) move under `session.*`. `session.ari` takes `use-site`, resume, the poll, the bell and sign-out. `nicotina.ari` loads it and links it. `api.ari` gets the request helpers. `site.ari` gets `site-key`, and `main.ari` writes `slot_of.<key>` (3.6). `session.cmd` takes `adopt` (3.8). The E2EE handle stops dropping the user id on a long host name (4.1). | as N2; a check that no `session.*` key ever holds a token; a host that adopts a session it made itself, and no `/user/login` from nicotina; two accounts on a 60-character host get two handles |
| N4.1 | **The controller as functions** (cy-pca/nicotina#51): `nic-init` and `nic-tick` in `ui/controller.ari`; nicotina.ari calls them | run.sh, unchanged |
| N4.2 | **The views as components:** `signin` (the forms inline, then who is signed in and Sign out), `profile`, `feed`, `dm` and `window` (the whole TX.WTF window), each `nic-init-view` over its own state; `nav.open` for the views a component doesn't show, `ui.goto` and `goto` for a host's; a sign-out elsewhere resets them. `tests/host.ari` and `tests/host_two.ari`, hosts that aren't nicotina. | `ari snapshot` of `tests/host.ari` (its own window; the profile, DMs and feed inside it) against a stub of its own: every view drawn, every request with the one kept session's token, no `/user/login`, the feed's `nav.open` for a profile routed to the profile component; with no session kept, each says it isn't signed in. `tests/host_two.ari` against two stubs: `sessions.<key>` by site, a feed of each side by side, each stub serving only its own account, one site signed out and the other still in. Then run.sh as before. |
| N4.3a | **Live updates** (3.9): `session`'s `/ws/events` connection on a single-use ticket, reconnecting with backoff; what's new on its events, every 30 s only without it; the bar's live icon; the stub's `/ws/ticket`, `/ws/events` and `--no-live` | `tests/session_test.ari`: live, an event pushed through, a drop and back, a sign-out closing it. tmux, FTXUI: the live icon with no badge, a DM pushed through the socket in the tray at once, the socket dropped and back on a new ticket, no `/notifications/count` over 32 s while live. A site without `/ws/ticket`: the icon's badge, and no socket asked for. |
| N4.3b | **What's new in the session** (3.10): `ses-news` finds the unread count, the new notifications and the conversations' new messages, into `session.alerts.count`, `session.dm.rows`, `.unread`, `.count` and the queue `session.news.items`; nicotina's poll goes, and it posts to the bell from the queue | run.sh as before (the tray, the bell, DMs, the live checks); `tests/host.ari` with no nicotina posting: live, the counts, a DM the stub pushes through the socket; the same host in `arigl snapshot --terminal`, and running in tmux in FTXUI and tvision |
| N4.3c | `tests/e2ee.sh`'s second site (two sites' encrypted DMs from one store), on a host with the `e2ee-*` verbs | `tests/e2ee.sh`: the second site's conversation opened from the same store, a handle for each site, both sites' messages opened at once in one app (`tests/host_two_dm.ari`, a DMs component a site), a round trip with e2ee.js on the second site, its server holding ciphertext only |
| N4b | **Guests** (3.7): `session.state: guest`, **Browse as a guest** on the sign-in form, the public routes for the feed, posts, replies, tags and search, and **Sign in to ...** in place of what needs an account | `ari snapshot` of the feed, a post and search as a guest in FTXUI and tvision: the stub sees no `Authorization` header on any request; Like reads **Sign in to like**, and opens the sign-in form; signing in from there keeps the post open |
| N5a | **The sign-in and the session self-contained** (2.1), for the sublevels app (cy-pca/sublevels#74), which mounts them alone | `tests/host_signin.ari`, a host with only the session and the sign-in: `ari check` with no warning at all; the form signed out; with a kept session, who is signed in and Sign out; in tmux, signed in once (one `/user/login`) |
| N5c | **The DMs self-contained** (2.1), for the sublevels app's signed-in users (cy-pca/sublevels#93) | `tests/host_dm.ari`, a host with only the session, the sign-in and the DMs: `ari check` with no warning given `--e2ee-store`, and none but the `e2ee-*` optional requirements without; a round trip between two such hosts on one stub, in tmux |
| N5d | **The feed and the profile self-contained** (2.1), for the sublevels app's views; `window` documented as staying whole | `tests/host_feed.ari` and `tests/host_profile.ari`, a host each with only the session, the sign-in and that component: `ari check` with no warning but optional requirements; with a kept session the feed shows charles's post and the profile ada's own, with no sign-in; `goto` opens a post and grace's profile, and asks the host (`nav.open`) for the views each doesn't show; the same in arigl `--terminal` |
| N5 | **The packages.** `recipes/nicotina-components/` and `recipes/nicotina/`, the `cvc://` copies, the README's install section, `publish-nicotina.yml`. CI builds both from the checkout into a prefix, packs them, and runs `tests/host_cvc.ari` there through `cvc://components/nicotina/...` with no `--component-path`. | CI's `packages` job (`ci/check-packages.sh`): every file installed; `cvc://` resolving with no warning but optional requirements (the feed's `request.open`, since N5d); a kept session through `cvc://`; the installed launcher, `main.ari` loading, a kept session opening the window |
| N6 | **The pairing code** (3.5) in `signin`, where the host has `oidc.device` and the site has a nicotina client | the stub grows the device endpoints and `/user/login/oidc`. `ari snapshot` shows the code in FTXUI and tvision. A tmux run approves it at the stub and lands signed in. local.sh runs it against a local txwtf with the client registered. |
| N7a | **nicotina as a shell's application** (3.12), the design | this section; S0, a page at a stub's own origin (`tests/stub_txwtf.py --web`) running arigl-web 4.0.11's shell with nicotina and a second application: one sign-in serving both |
| N7b | **main.ari with no arguments** (`shell_entry.json`, its defaults); then the session watching a credential another app binds (3.12) and a browser check | `tests/run.sh`: the installed shell with nicotina from a catalog, signed in from the entry's store at the site `shell_entry.json` names, tx.wtf without it, no warning; `tests/peer_events_test.ari`, a second session sharing only the credential, seeing signed_in, signed_out, switched and signed_out for a refused token |
| N8 | **Multi-device DMs** (4.1), once txwtf and libcvc have them: `dm` seals for every device of a conversation's people, and lists your own devices beside the key controls | the stub with two devices for one account: a message sent from one is read on both, and on a peer's two |

N2 and N3 change no behaviour, so they can merge before N4 is written. N6 doesn't depend on N4
or N5: it can be written into today's `ui/signin.ari` and move with it.

The consumer's own work, mounting these components in the sublevels shell (§4.1) and listing
`session.dm.rows` beside NMDC PMs in its conversations (§4.3), is sublevels' own, after N4. That's
the reason for `tests/host.ari`: it's the contract test on this side, so nicotina never needs
sublevels to test its components.

## 7. Decisions for Joe

| # | Question | Recommended |
|---|---|---|
| CD-1 | Mount (`load:`) or import? | **Decided (Joe, 2026-11-26): mount.** A component's state stays its own, and the host talks to it through holes. Only `api` is imported. |
| CD-2 | Which components first? | `session`, `signin`, `profile`, `feed`, `dm`, `window` (section 2). Alerts, search, mail and admin come later, on request. |
| CD-3 | Where do the files go? | `share/nicotina/components/` in the repository and the install, with shims under `share/libcvc/ariadne/components/nicotina/` for `cvc://` (section 5). |
| CD-4 | Do two apps on one machine (nicotina and the sublevels app) share their sign-in and their keys? | **Revised after reading the E2EE code (4.1).** Each app keeps its own `--credential-store`, so each signs in once. But both point `--e2ee-store` at **the same file**. Separate stores would each publish an identity for the account and wipe the other's prekeys, because TX.WTF keeps one identity per account. Only one app at a time holds the store; the other's DMs say it's in use. Multi-device E2EE (CD-8) removes the limit. |
| CD-5 | The pairing code needs a nicotina OIDC client on each fleet site. Register them? | Yes, as a deploy step on each site, with one client id everywhere if `register-oidc-client` can be given one (not checked); otherwise a table in `site.ari`. Until then `signin` offers the password form alone. |
| CD-6 | The packages: names, organisation, versions | `nicotina-components` and `nicotina`, under cy-pca, both starting at nicotina's `meta.version` (0.0.1) and moving together. |
| CD-7 | Guests (3.7) | Yes, in N4b. txwtf adds a public profile route and a setting that turns guest browsing off. Both are txwtf changes; nicotina works without them, with authors' names that open nothing for a guest. |
| CD-8 | Multi-device E2EE in TX.WTF (4.1, designed in cy-pca/txwtf#18), the only way to encrypted DMs in every client: phone, browser and desktop at once | **Yes, as a txwtf protocol change first** (device ids, every device's bundle, a wrapped key per device, `dr-v2`), then libcvc's store and verbs, then nicotina (N8). It needs a design in txwtf before any code. |
| CD-9 | One identity across TX.WTF, the conference rooms and the hub (3.8) | **TX.WTF's account is the root,** as sublevels' roadmap already says: arisrvx's authenticate hook accepts the TX.WTF session, and the device key proves the device. That design is cy-pca/sublevels#39. nicotina's part is `adopt` and guests. |
| CD-10 | Site-named mounts for sites added while running (3.6) | L27, a repeated `load:` over a key's children with `{key}` (transfix/libcvc#1585, open). Until it's in a release, `slot_of.<key>`. |

## 8. Not in scope

- Anything Direct Connect: hubs, file sharing, NMDC private messages, hub ports, share folders.
  That's the sublevels client's.
- Merging a person's TX.WTF and NMDC conversations: sublevels' CU-D6. `dm` publishes its rows, and
  the host does the merging.
- cyprty's conference components, which need the same treatment in cy-pca/cyprty.
- The libcvc, txwtf and sublevels work this note asks for, which each repository designs and
  builds:
  - libcvc: L27, the browser's E2EE store, a store broker, and the multi-device verbs;
  - txwtf: the public profile route, the guest setting, multi-device E2EE, and deploying a txwtf
    with the device grant;
  - sublevels: the unified identity of CD-9.

  N2 to N6 run on the packaged hosts, 4.0.9. If N4 finds another gap (a mounted component's
  widgets reached by a host's `keys:`, say), it goes to libcvc as a generic feature, as every
  L-item has.
