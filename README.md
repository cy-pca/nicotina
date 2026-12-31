# nicotina

**nicotina** is a client for [TX.WTF](https://tx.wtf) instances, written as
[Ariadne](https://github.com/transfix/libcvc/blob/master/docs/ARIADNE.md)
documents. The same documents run as a native desktop app, **in the terminal**, and in
the browser.

> **Status: M0 drafted.** You can sign in (username, password and the emailed code), read
> your home feed (a card a post, with its attachments), and see your profile, laid out as the
> TX.WTF web app lays one out (a banner, the card, and Posts, Replies and Balances tabs), in
> `arigl`, in `ari` with either terminal backend, and from the launcher. It needs libcvc features that are still open pull requests, so for now it
> runs only against a local libcvc build that merges them. See
> [Running M0 today](#running-m0-today) and [docs/ROADMAP.md](docs/ROADMAP.md).

## How it runs

The client is **documents only**: `.ari` files plus `.ari` components. It runs
in **unmodified** Ariadne hosts from [cvcpkg](https://cvcpkg.org), with no
custom host binary, compiled-in widget or patch.

```bash
cvcpkg install nicotina
nicotina --instance https://tx.wtf
```

Two packages, both documents only (their recipes are in `recipes/`; the `packages` job in CI
builds, packs and checks them, and `publish-nicotina` publishes them to cvcpkg.org by hand):

- **`nicotina-components`**, nicotina's TX.WTF views as components another app mounts
  ([docs/COMPONENTS.md](docs/COMPONENTS.md)): one site's session, the sign-in, a profile, the
  feed, DMs and the whole window, in `share/nicotina/components/`, with the libraries they import
  (`share/nicotina/ui/`, `site.ari`). A stock ari or arigl in the same prefix finds each as
  `cvc://components/nicotina/<name>.ari`, with no flag. It depends on `ari`.
- **`nicotina`**, the app, which depends on `nicotina-components`, `ari` and `arigl`. It installs:

- `share/nicotina/`: the app's documents (`main.ari`, `nicotina.ari`) and the fleet's network
  policy (`fleet.policy`).
- `bin/nicotina` (`nicotina.cmd` on Windows): a launcher script. It runs the
  client's main document in a stock host, with the host flags the client needs: the
  network for the chosen instance's origin and the TX.WTF fleet's sites (`fleet.policy`) and
  nothing else, and a credential store for the session tokens:
  - `arigl` (ImGui) on a desktop;
  - `ari run` in a terminal. It runs over SSH, uses either of ari's terminal
    backends (FTXUI, tvision), and is selected with `--terminal` or picked
    automatically when there's no display.

**The terminal is a first-class target, not a fallback.** Every feature has to
work and be tested in `ari` as well as `arigl`. The windows are laid out for an 80x24
terminal first; ImGui adds to them (a Details window) rather than the other way round.

In the browser, an instance serves the same documents next to the generic arigl
wasm shell, at `https://<instance>/apps/nicotina/`.

### The launcher

```
nicotina [--instance URL] [--terminal] [--backend ftxui|tvision] [host flags...] [-- doc args...]
```

| Option | What |
|---|---|
| `--instance URL` | the TX.WTF site the sign-in form starts at, `https://tx.wtf` by default; its Site combo offers the fleet's others |
| `--terminal` | run in the terminal even where there is a display |
| `--backend ftxui\|tvision` | the terminal backend (FTXUI by default); implies `--terminal` |
| `--dry-run` | print the host command instead of running it |
| other options | go to the host, before the document (`--fps 30`, `--no-mouse`, ...) |
| after `--` | go to the document: `--user NAME` fills in the sign-in form; `--start profile` opens the profile first, not the feed (`--start mail` your mail; `--start signup`, with no session kept, a new account's form); `--sites URL,URL` adds sites to the Site combo (allow each with `--net-allow`) |

It picks the terminal when there is no display: no `DISPLAY` or `WAYLAND_DISPLAY` on
Linux and the BSDs, or an SSH session without X forwarding anywhere. It runs

```
arigl run --net --net-allow <origin> --net-policy <prefix>/share/nicotina/fleet.policy \
  --credential-store <config>/nicotina/credentials <prefix>/share/nicotina/main.ari --instance <URL>
```

or `ari run [--backend tvision] ...` in a terminal (or `arigl run --terminal ...` where only
arigl is installed). In a terminal it runs `ari-media` (ari with sound and video, the `ari-media`
package) instead of `ari` where that is installed. `<config>` is `$XDG_CONFIG_HOME` or `~/.config`, and `%APPDATA%` on
Windows. `<prefix>` is the launcher's own directory's parent, so it works from an install
and from a checkout alike. It takes `ari` and `arigl` from `<prefix>/bin`, else from `PATH`;
`NICOTINA_ARI` and `NICOTINA_ARIGL` name others.

### Sites: the TX.WTF fleet, several at once

The sign-in form's **Site** combo lists the sites nicotina can sign in to: `--instance`'s first,
then `--sites`', then the TX.WTF fleet's (txwtf-fleet's `fleet.yaml`, ring by ring: tx.wtf,
social.sublevels.net, social.thegermfactoryrockclub.com, texasdogecoin.com, ncviz.com,
asilaydating.com, sno-bunny.com, social.cyberpcangel.com, cvcpkg.com, riveras.net, rivera.rocks,
rivera.zone, rivera.world, dev.tx.wtf, dev2.tx.wtf), each only where the host may reach it. So the
launcher's `fleet.policy` offers them all, and a page in a browser the ones its config allows.
Under the combo, the picked site as its own sign-in page shows it (txwtf's public
`/social/site-info`): its name, tagline and txwtf version, beside its logo where the host draws
pictures and may reach the logo's URL.

You can be signed in to several at once. Each site is its own copy of the client (`main.ari`
loads `nicotina.ari` once a site): its own sign-in, session, windows, and menu in the bar, named
by its host (libcvc 4.0.7; before it, "nicotina 1", "nicotina 2"...). The tray is one for them
all (below).

- **nicotina > Sign in to another site** opens a second sign-in form, at the first site no window
  is at; its Site combo picks another. A form has **Close** while another site is open.
- **A site's own menu** holds Home, Back, Forward, Show the window, Maximize the window, New post,
  Messages, Your profile, Admin, Refresh and **Sign out**: that site only. Its window closes,
  unless it was the last, which shows its sign-in form again. The profile's Sign out is the same.
- **nicotina > Sign out of every site** signs out of them all, and leaves the first one's form.
- One session a site: the combo won't move a form to a site another window is signed in to.
- With `--credential-store`, every site's session is kept, and the next start opens each one,
  signed in.

### A new account, and your email address

The sign-in form's **Create an account** opens a new account's form at the site picked, as the
web app's registration page has it: Username, Name, Email, the password twice, and an invite
code. The form asks the site whether sign-up is open or invite-only (`GET /invite/mode`, public)
and says which; where it is invite-only, the code is required. **Create account** posts
`/user/register`, then signs in to the new account and opens its profile's Settings. The
passwords leave the state as they are sent. The site's refusals (a username or an address
someone has, an invite code that won't do, a password too short) show under the form, and
**Back** returns to the sign-in form. `--start signup` opens the form, where no session is kept.

The profile's **Settings** shows your email address and whether it is verified. Until it is,
there is a code to type in: txwtf emails one as it makes the account, **Send code** sends another
(`POST /email/verify/send`; a site that sends no email says so), and **Verify** sends it back
(`POST /email/verify`).

### The session token

The host holds the tokens, never the documents:

- Sign-in posts to `/user/login` with `capture_auth`. The host takes `token` out of the reply,
  keeps it as the site's own credential, `txwtf.<host>` (`txwtf.tx.wtf`: `site.ari`'s
  `site-cred-name`) bound to the site's origin, and hands the document the reply with
  `"[redacted]"` in its place. A session kept before nicotina knew more than one site, under
  `txwtf`, still signs in; the next sign-in keeps its token under the new name.
- The session lasts an hour, TX.WTF's default. The sign-in form's **Advanced options** pick a
  longer one (4, 8 or 12 hours, a day, a week or 30 days), as the web app's do; the form sends
  it as `expire_delta`, and an emailed code keeps it.
- Every later request names the site's credential (`auth:`), and the host adds the
  `Authorization` header to requests to that site's origin only.
- With `--credential-store`, the host keeps them across runs in an owner-only file (0600 in a
  0700 directory), and the next start signs in from them. Sign-out posts `/user/logout` and
  drops that site's (`net-auth-forget`).
- So it never enters the state tree, a frame or a log. `tests/run.sh` checks that no output
  carries one.

The document declares `requires: [net, net.auth, ...]`, so a host started without `--net`
refuses to load it and says what is missing.

### The tray: notifications and new messages

Where the host has the menu bar's tray and its notification feed (transfix/libcvc#1241, in the
release after libcvc 4.0.0), the bar's right end is the web app's bar, one for every site you're
signed in to:
- **The bell** is the host's notification feed, and it is always there (libcvc 4.0.5). Every
  site's unread TX.WTF notifications go into it, and so does a direct message that comes while
  its conversation isn't open, each entry named by its site. Its badge is the unread count; a
  click on an entry opens its post, profile or conversation in that site's window (brought to the
  front), and marks a notification read at its instance. Opening a site's Alerts marks its
  notifications read, as the web app does.
- **The mail icon** counts the conversations with a message you haven't read here, every site's
  together; a click opens the DMs of the first site that has one (else the first site signed
  in), where they are marked ●.

- **The live icon** (⇅ in a terminal) says whether each site you're signed in to has its live
  connection: no badge while every one does, else how many don't. Its menu says each site's.

What's new comes over that live connection, txwtf's `/ws/events`, as it happens: each site's
session opens one with a single-use ticket (`POST /ws/ticket`), never its token, and connects
again after a drop. Only where it can't (a host without WebSockets, or a site without
`/ws/ticket`, as txwtf 0.4.0's) is what's new asked for every 30 s, as the web app polls. txwtf's
conversation list carries no unread count, so nicotina counts the messages that come while it
runs. An older host keeps the count beside Alerts, and the ● in DMs.

A site's menu's **Maximize the window** does what the title bar's maximize button does
(ImGui and FTXUI; tvision's zoom box is its own). On a phone the window starts maximized
(`maximized: phone`, libcvc 4.0.4): it fills the screen under the menu bar until you restore it.

### The bar's buttons and the feed's choices

In a window the bar is a colour emoji a button: 👈 Back, 👉 Forward, 🏠 Home, 🏷 Hashtags, 🔍
Search, 🔔 Alerts, 👤 Profile, 📝 New post, 💬 Messages and 🛠 Admin, each named in its tooltip.
Where the host draws the chosen button of a row pressed in (`button.selected`, libcvc 4.0.4), the
button of the view you're on is, and the feed's Following, Everyone and Friends are buttons too
(👥 🌐 🤝), the one showing pressed in. An older host keeps the radio row.

Any of them can show one of the instance's custom emoji instead: `main.ari`'s `init:` names them
(`ui.nav_emoji`, a name or a few comma separated, the first the instance has). After a sign-in
nicotina looks them up (`GET /social/emojis`) and, where the host draws a picture on a button
(`button.icon`), shows TX.WTF's picture for it (`/social/emojis/ID/image`). The button keeps its own
emoji until the picture loads, and if it can't: a browser needs the picture served with CORS, as
tx.wtf serves its own copies (atx-crypto-club/txwtf#350). A terminal keeps the words.

Where a click on a group is its own (outside a terminal), a list's row is the click: a hashtag,
a notification, a conversation, a reply. Its text is as long as it is, so a phone's narrow window
reaches it. A terminal pads the row to a column and puts Open after it.

### Search

The search view looks in what its checkboxes tick: Posts, People and Hashtags (all three at
first; a change asks again), as `GET /search/search?categories=`. A person found is a card of
their picture, handle and what they say about themselves; a hashtag a card of its name and count;
a post its card, as the feed shows it. A click on a card opens what it is.

### What it keeps

For the run, the client keeps what TX.WTF sent in its own state tree, under `cache.*`: each post
it has read (`cache.post.ID`, five minutes) and each of the feed's choices (`cache.feed.MODE`,
every page loaded, three minutes). Home, the feed's choices, a post's view and search's cards
show what's kept at once instead of asking again. Anything you do to a post (like, dislike,
repost, reply, delete, a new post) drops what's kept of it and of the feeds; Refresh asks
TX.WTF again; signing out drops it all. Pictures and video are the host's to keep: its HTTP
cache.

### Direct messages, and the encryption keys

The bar's **DMs** (or Message on someone's profile) lists your conversations and opens one: its
last 30 messages, oldest first, and a box that sends. A message's emoji draw as a post's do: a
standard one's character, a custom one's picture (its `:name:` in a terminal).
- **A plaintext conversation** goes through `/social/dm/...`.
- **An end-to-end encrypted one**, TX.WTF's lock, goes through the host's `e2ee-*` verbs
  (libcvc 3.7.14). The host seals and opens the messages, wire-compatible with the web app (X3DH
  and a Double Ratchet over libsodium), and keeps the keys as it keeps the session token. The
  documents never hold one.
  - **Where the keys live.** The launcher passes `--e2ee-store` (`~/.config/nicotina/e2ee`,
    `%APPDATA%\nicotina\e2ee` on Windows) to a host that has the flag. The store is an
    owner-only file locked to one running client.
  - **Opting out.** `NICOTINA_E2EE=0` leaves the keys out.
- **On a host without the verbs** (an older libcvc, or the browser for now), an encrypted
  conversation stays locked and says why. Plaintext ones work everywhere.

The keys are this device's:
- **The first encrypted conversation** you open makes your keys and publishes the public half
  (`POST /e2ee/keys`).
- **DMs has the key controls.**
  - **Back up keys** stores them at the instance under a passphrase (Argon2id; the server keeps an
    opaque blob).
  - **Restore keys** takes them from that backup on another device.
  - **New keys** replaces another device's. Messages sealed for the old keys stay unreadable here.
- **Sessions are per device in TX.WTF's design.** A conversation whose session another device
  holds shows its messages as "encrypted on another device", and nicotina won't write in it: a
  new session there would break the other person's copy.

### Calls

A conversation, with one person or a group, has **Call** and **Video call** where the site has
calls on (`GET /calls/config`) and the host opens relay links (libcvc 4.0.21's `relay-open` and
`relay-device-key`). The windows are libcvc's call components (`cvc://components/call.ari`):
nicotina does the signalling with TX.WTF ([components/calls.ari](share/nicotina/components/calls.ari)), and the
components the link, its end-to-end encryption, the media and the tiles.
- **Calling.** `POST /calls` starts the call (or finds the one live in the conversation), and this
  device accepts it at once. A call TX.WTF refuses says only "That call is unavailable." (403),
  "You're in another call." (409) or "Too many calls: wait a minute, then try again." (429).
- **Rung.** A `call.ringing` on the session's live socket opens the incoming-call dialog: who
  calls (their display name, else their username, else looked up once by id, else "Someone"), a
  guest badge, the group's name, and a warning when someone you've blocked is in the call (TX.WTF's
  `blocked_present`, and your blocks, asked for on each call, against the members). Accept with audio, Accept with video
  (on a video call) or Decline (`POST /calls/{id}/decline`). Answered or declined on another of
  your devices, the dialog closes and says so. A ring you never answer leaves "Missed call from X"
  in the conversation, until you sign out.
- **Joining.** The relay URL (from `/calls/config`), this device's key for it, `POST
  /calls/{id}/accept`, the call key set (`GET /calls/keys`) and the site's issuer (OIDC discovery,
  its host the site's, never read from the token), then the call window. The link opens at that
  relay URL, the one the device key was made for: an accept that names another relay is left,
  not joined. A call is only joined end-to-end encrypted. A link that drops is joined again once, on a new token (`POST
  /calls/{id}/token`); then the call is lost. Hang up leaves (`POST /calls/{id}/leave`).
- **A guest** (the site's own, signed in by its device key) calls and is called with its own
  credential.

### Mail

The site's webmail, as the web app's Mail is: your mailboxes at the site (Mail-in-a-Box, through
txwtf's `/mail` routes). It is the bar's **📬** where the bar is icons, and the site's menu's
**Mail** everywhere (a terminal's bar has no room for it); `--start mail` opens it, and
`mail:sent`, `mail:drafts:UID` or `mail:new` a folder, a message or a new email.
- **A folder** is a page of ten messages, the newest first, ● on one not read; Older and Newer
  page through. The mailbox is a combo where you have several, and the folders are Inbox, Sent,
  Drafts, then the rest the site has.
- **A message** shows who it is from and to, when, and its text, plain: its text part, or its
  HTML part's text where it has none (Ariadne draws no HTML). Its attachments show as a post's
  do, a picture in the message, a video with a player, a row each with View, where the site
  gives each a URL. txwtf 0.4.0 gives none: **Save to files** copies one into your files at the
  site (txwtf's own "Save to my files"), and it shows from there. **Save** (libcvc 4.0.9) saves
  one on this device.
- **Write**, **Reply**, **Reply all**, **Forward** and a draft's **Edit** open the form: To, Cc,
  Subject, the text (Enter adds a line; Send sends), and files attached with the host's file
  picker, sent up as a new post's are but private, then attached by id. **Save draft** needs a
  txwtf with `POST /mail/{id}/drafts`, which 0.4.0 doesn't have; it says so there.

### The main window, in libcvc's shell

In libcvc's shell (4.0.16 or newer), the shell's Settings has a **nicotina — Main window**
page (libcvc's SH18b section 9). Its **Use one of my pictures or videos...** opens a window of
your own files at the site (`GET /social/files/search`, newest first, a page at a time):
pictures drawn small, videos by name with ▶, a Pictures / Videos switch, and a Name field.
Encrypted files are left out. Click one (where a host has no clickable groups, its **Use**) and
nicotina asks the shell to show it behind your windows, at its own URL
(`/social/files/<id>/content`), fetched with your sign-in to that site, as **Fill**. The shell
may ask you first (its Settings, *May change the main window*), and its page then says nicotina
set it, with **Put back**.
- Signed in nowhere, the page says *Sign in to tx.wtf to choose one of your pictures*, naming
  the site by its host, or *Sign in to choose one of your pictures* where nicotina offers more
  than one site. Signed in to several sites, a **Site** combo picks one.
- Alone, nicotina has no main window to change, and in a shell that doesn't grant
  `request.main_window` the page says the shell doesn't let it.
- **The fetch.** libcvc 4.0.16's shell fetches the file with its own credentials. When
  nicotina's catalog entry keeps a credential store of its own, as `bin/nicotina` does, the
  shell holds no session for the site: its page says the picture needs your sign-in, and the
  colour shows. A libcvc that fetches with the store of the application that set the picture
  (in progress after 4.0.16) shows it.

## Running M0 today

M0 runs in the stock hosts: the `ari` and `arigl` packages from cvcpkg.org, 3.7.8 or newer
(the first libcvc release that publishes `arigl`). Everything M0 needs from libcvc has merged
and is released. Install them into a prefix, and run the client from this checkout with the
launcher pointed at them:

```bash
cvcpkg install ari arigl --prefix ~/nicotina-hosts --config release --link shared
export NICOTINA_ARI=~/nicotina-hosts/bin/ari
export NICOTINA_ARIGL=~/nicotina-hosts/bin/arigl
bin/nicotina --instance https://dev.tx.wtf                      # a window
bin/nicotina --terminal --instance https://dev.tx.wtf           # FTXUI
bin/nicotina --backend tvision --instance https://dev.tx.wtf    # tvision
```

In the terminal, Tab moves between fields and buttons and Enter presses a button. Signed in,
you see your home feed: Left or Right on its Show row picks Following or Everyone, Tab walks the
cards (the window scrolls to keep the focused one in view), a card's Open shows the whole post,
and Load more, at the end, adds the next page. A post opened whole has Like, Dislike, Repost and
Author (and Delete on your own), and under it its replies, each a card as in the feed (a post
looks the same wherever it is shown). Profile opens the profile: Tab reaches its tabs (Posts, Replies,
Balances, Settings, Calls) and Left or Right picks one; Older and Newer page through the posts; Settings
is your content filter, Hide below, the score (likes less dislikes) under which the instance
leaves posts out of your feeds. Calls is who may call you there (everyone, accounts or your
contacts; guests; guests' DMs; who sees you in a call; countries), each saved as you pick it,
and whom you've blocked, with Unblock. Another's profile has Block and Unblock. Feed goes back. F10 opens the Sites menu (Sign in to another
site, Sign out of every site, Quit), and Right the site's (Home, Profile, Refresh, Sign out...);
Ctrl-C quits.

### With cvcpkg

Once the `ari` and `arigl` packages publish with these features, `cvcpkg install ari arigl`
and put that prefix's `bin` on `PATH`; `bin/nicotina` from a checkout then finds them. Once
the `nicotina` recipe lands (M4), `cvcpkg install nicotina` installs the launcher beside them.

### In the browser

Serve the `arigl-web` package's files, the contents of `share/nicotina/`, and
[web/ariadne.config.json](web/ariadne.config.json) in one directory, such as `/apps/nicotina/`
on the instance itself:

```
/apps/nicotina/index.html arigl-web.js arigl-web.css arigl.js arigl.wasm   (arigl-web)
/apps/nicotina/ari.html ari.js ari.wasm ari-web.js ari-web.css xterm/      (arigl-web, the terminal page)
/apps/nicotina/main.ari ui/signin.ari ui/home.ari ui/feed.ari              (share/nicotina)
/apps/nicotina/ariadne.config.json                                         (web/)
```

`/apps/nicotina/` is the ImGui client and `/apps/nicotina/ari.html` the terminal one. The
config passes `--net`, which lets the document reach the page's own origin and no other,
and `--instance {origin}`, which the pages replace with that origin, so the same config
serves every instance. A browser keeps the token in memory, so a reload signs out. Serving the
client from an instance waits for txwtf to serve `/apps/` (T2 in txwtf's roadmap). The pages
themselves run on cyberpcangel.com:

#### On cyberpcangel.com

| URL | Client |
|---|---|
| https://cyberpcangel.com/nicotina/ | ImGui |
| https://cyberpcangel.com/nicotina-term/ | the terminal (FTXUI in xterm.js) |
| https://cyberpcangel.com/nicotina-term/ari_tvision.html | the terminal (tvision) |
| https://cyberpcangel.com/nicotina-pixels/ | the terminal, its pictures in real pixels (xterm.js's image addon), once arigl-web has it |

They are public, use https://tx.wtf, and come from the same documents. cy-pca/ops (the
private repo that holds cy-pca's production deploys) publishes them after each push to `main`
whose CI passed, when something has moved, and on demand. The pages are the `arigl-web` package from cvcpkg.org (single-threaded,
so no COOP/COEP headers). [deploy/cyberpcangel/](deploy/cyberpcangel/README.md)
describes the chain and how to run it by hand.

cyberpcangel.com is not a TX.WTF instance, so the API is cross-origin:

- Its page config names the instance (`--net-allow https://tx.wtf`, `--instance https://tx.wtf`)
  and pins the document (`src_param: false`).
- The instance must allow the origin `https://cyberpcangel.com` in its CORS settings.

tx.wtf allows it (`TXWTF_CORS_ORIGINS=https://cyberpcangel.com`, atx-crypto-club/txwtf#312),
since 2026-10-30. So signing in from the pages reaches tx.wtf.

## Tests

Three suites drive the real client the way a person does: `bin/nicotina --terminal` in a tmux
pane with FTXUI and with tvision, plus `ari snapshot` and `arigl snapshot`. `ari snapshot` lays
a frame out with FTXUI whichever backend it is given, so the tmux runs are what check the
tvision desktop itself. All three need tmux, and Linux for now. Each one searches every output
for the passwords and session tokens at the end; none may appear. All take `ARI` and `ARIGL`
(else `ari` and `arigl` from `PATH`), and keep their outputs in `$NICOTINA_TEST_OUT`.

**`tests/run.sh`: a stub instance** ([tests/stub_txwtf.py](tests/stub_txwtf.py), Python
stdlib only, about 45 s). It needs nothing else, so it is the one for CI.

```bash
ARI=$NICOTINA_ARI ARIGL=$NICOTINA_ARIGL tests/run.sh
```

- `bin/nicotina --dry-run`: the host, the flags and the credential store it picks.
- `ari check`: without `--net` the document refuses to load, naming what it needs.
- `ari snapshot`, FTXUI and tvision: the sign-in form; a stored session resumed (the home feed,
  and the profile); every kind of card (pictures, a video, a recording, a PDF, a repost, a paid
  post, rich text); an empty feed; an expired session (back to the form, and the host forgets
  it); an instance that doesn't answer; your content filter (the profile's Settings), and a
  hashtag's posts with a post scored below it left out. A new account's form (`--start
  signup`), open and invite-only; your email address on Settings, verified, and not yet (with
  Send code and Verify). The Admin view's parts (each list a page of ten and Load more, and its
  filters; the site's settings, the time zone as a region and a place, one IANA doesn't name;
  the mail servers and federation), an account and a
  group, as ada, the stub's administrator, with Delete on anyone's post, and none of it for
  anyone else. The site's traffic figures (Stats) as grace, no administrator; a site that hides
  some of them, one that has turned them off, and one that refuses them; and signed out, in the
  sign-in form's place.
- `arigl snapshot`, as text (`--terminal`) and as a PNG.
- `ari snapshot`, direct messages: the conversations, a plaintext one with its box, and an
  encrypted one on a host that keeps no keys (locked, saying why, with no box).
- `ari snapshot`, mail (`tests/stub_mail.py`): an inbox, a message with a picture, a video and a
  PDF, an HTML-only one as its text, Drafts and a draft, the form, an account with no mailbox,
  and a message from a txwtf 0.4.0 site, whose attachments have no URL. In tmux: a reply sent, a
  new email with a Cc and a picture saved as a draft and sent, and Save to files on 0.4.0.
- `ari test tests/main_window_test.ari`, the main window's picker in a stand-in shell: nothing
  listed signed out, ada's pictures newest first and a page at a time to the end, the Videos
  switch, a search by name, and the exact look a picture and a video send (`image.src`,
  `image.auth`, `image.fit`, or the `video.*` ones), as the shell writes it, and when it asks.
  The stub's log shows the pages asked for with ada's session and the file's content route.
- In tmux: sign in to the home feed; a post opened whole and back; Load more; Everyone; a
  direct message sent; the profile's tabs (Replies, Balances) and an older page of posts; a post
  with a picture and a big file attached (the Open file window, then the uploads, which the stub
  must get whole), where the host can; start again still signed in, sign out; a wrong password;
  the emailed code, wrong and then right; a new account made with an invite code where sign-up is
  invite-only, signed in to and its address verified; an account that must change its password first; the
  whole feed and profile in an 80x24 pane; Hide below changed and back; Dislike, a Like taking
  it off and it taking the Like off; an administrator's Delete on someone else's post, which asks
  first (Keep it, then Yes, delete it). And
  the Admin view: the accounts sorted, a group's members, found, and Load more; an account
  disabled (its sign-in refused), enabled and made an administrator; a group's members and its
  permissions; a group found, made and deleted; sign-up and invite codes, by state; the site's
  title, its time zone found and saved, and a form the client refuses (nothing sent); the mail
  servers and federation, refused and saved; the log (asked for only once a filter is picked
  or Show all pressed) by order, account and Load more; an
  administrator whose rights went, refused by the instance (its words under Save) but still
  signed in. Stats: its countries over a week, and (FTXUI) the nicotina menu's Stats; signed
  out, the sign-in form's Site traffic and Back to the form.

**`tests/e2ee.sh`: an encrypted conversation with TX.WTF's own web client crypto.**
- **The two sides.** nicotina, on a host that keeps keys (libcvc 3.7.14), is one side;
  [tests/e2ee_peer.js](tests/e2ee_peer.js) runs txwtf's `e2ee.js` and `messaging-e2ee.js`, as
  the web page does, for the other.
- **The steps.**
  1. ada opens the conversation, and the host makes and publishes her keys.
  2. mary (e2ee.js) writes first.
  3. The host opens it.
  4. ada answers, typed in tmux.
  5. e2ee.js opens the answer.
- **The checks.** The server holds only ciphertext, the key store is owner-only, and no output
  shows a key or a token.
- **What it needs.** A host with `--e2ee-store`, node with `libsodium-wrappers-sumo` 0.7.15 (the
  build the TX.WTF page loads), and the TX.WTF web app's scripts. Those are `txwtf-spa`
  (cy-pca/txwtf-spa): `TXWTF_SPA` names a prefix it is installed in, or a checkout of it.
  `TXWTF_JS` still names the `js/` directory itself. Without them it skips.

```bash
cvcpkg install cy-pca/txwtf-spa --prefix ~/opt/txwtf-spa
TXWTF_SPA=~/opt/txwtf-spa NODE_PATH=... ARI=$NICOTINA_ARI tests/e2ee.sh
```

**`tests/shell.sh`: nicotina in libcvc's application shell** (libcvc's ARIADNE_SHELL.md 4.12, the
nicotina golden, nicotina's half; about 10 s, no tmux).
- **The setup.** The shell (`cvc://components/shell.ari`) opens nicotina from its catalog with a
  network policy and a credential store of its own, as `bin/nicotina` runs it, signed in as ada.
  A post at the top of her feed links to a page and to an application
  ([tests/fixtures/shell_app](tests/fixtures/shell_app)) that the test packs with `ari pack`,
  signed with a key made for the run, and the stub serves.
- **The steps.** `ari snapshot --click` clicks the post's links in nicotina's card, as the mouse
  does: the page is not a document, so nicotina copies it; the application opens at once, beside
  nicotina, with the shell's badge (the stub's origin, pinned by the link, signed), its dataset
  loaded from the pack. Then the shell's Settings: nicotina's Main window page, its picker, a
  picture clicked, the shell's question answered Allow, and the shell's page naming the file and
  nicotina as the one that set it. Then the file fetched with ada's session, from nicotina's
  store, where the shell does that (after libcvc 4.0.16; 4.0.16 skips this check, saying why),
  and never without it.
- **The checks.** The opened application asks the stub who is signed in with nicotina's
  credential name and finds none (the shell keeps credentials per principal), while nicotina's
  own requests carry ada's token; the pack is fetched once; no output shows a token.
- **What it needs.** An `ari` whose shell grants `request.open` and whose `snapshot` clicks
  (libcvc's SH14 and SH15). With an older one it skips. A libcvc build's `ari` finds the shell
  with `COMPONENTS` (its `src/cvc/ariadne`).

```bash
ARI=~/src/libcvc/build/bin/ari COMPONENTS=~/src/libcvc/src/cvc/ariadne tests/shell.sh
```

**`tests/local.sh`: a real txwtf instance it starts itself** (about 70 s). It uses txwtf's
own server from a cvcpkg prefix, on a fresh SQLite database.
[tests/txwtf_local.py](tests/txwtf_local.py) makes the accounts with txwtf's core functions:
one with SCRIP minted, one with the emailed second factor, and one that must change its
password. [tests/smtp_sink.py](tests/smtp_sink.py) receives the instance's mail, so the test
signs in with the code from the real email. It also checks:

- that the server refuses a token after sign-out;
- the 429 txwtf answers once its login rate limit is used up;
- a server that has gone away;
- an account made through the client's Create an account, and its address verified with the
  code the server emails;
- the Admin view against the server's own admin routes: an account disabled (the server refuses
  its sign-in) and enabled, a group made, a member added and removed, a permission granted and
  revoked, the group deleted, an invite code made and turned off, the system log;
- the moderation baseline: a post disliked, a content filter of 0 leaving it out of the public
  timeline and the default bringing it back, and the post deleted by the administrator (where
  the txwtf has atx-crypto-club/txwtf#324; an older one refuses it, and that step is skipped).

```bash
# once, from a txwtf checkout (cy-pca/txwtf):
cvcpkg install-deps recipes/txwtf-cp312 --prefix ~/txwtf-prefix --fallback-to-source
cvcpkg build txwtf-client-cp312 --no-deps --prefix ~/txwtf-prefix
cvcpkg build txwtf-cp312 --no-deps --prefix ~/txwtf-prefix
# then:
TXWTF_PREFIX=~/txwtf-prefix ARI=$NICOTINA_ARI ARIGL=$NICOTINA_ARIGL tests/local.sh
```

`txwtf-cp312` and `txwtf-client-cp312` are built from the txwtf repository's own `recipes/`
(the client is not in the public catalog). Every other dependency is a published cvcpkg
package.

**`tests/live.sh`: a live instance, as a test account.** For example dev.tx.wtf. It reads the
account from an owner-only env file outside the repository (`NICOTINA_TEST_INSTANCE`,
`NICOTINA_TEST_USER`, `NICOTINA_TEST_PASSWORD`) and types the password through a tmux buffer.
It covers a wrong password, the profile and balance, resuming the session, and sign-out. Use a
test instance and an account made for it, never a person's account.

```bash
NICOTINA_LIVE_ENV=~/.config/nicotina/dev.tx.wtf-test-account.env tests/live.sh
```

**CI.** [`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs `tests/run.sh` and
`tests/shell.sh` (`unit`; the second skips until a released `ari` has libcvc's SH15)
and `tests/local.sh` (`integration`, with txwtf from cvcpkg) on GitHub-hosted runners, for every
pull request and every push to `main`. [ci/README.md](ci/README.md) has the details and the same
steps to run locally. Both jobs install the `ari` and `arigl` packages from cvcpkg.org, as a
person does. `tests/live.sh` runs only by hand, since it needs a test account.

## What it talks to

The client uses only an instance's public API:

- the REST API, documented at `/docs` on any instance. M0 uses `POST /user/login`,
  `POST /user/login/2fa`, `GET /user/` (the signed-in user's profile),
  `GET /social/timeline/home` and `/social/timeline/public` (the feed, `mode=latest`, paged by
  `before_id`), `GET /social/posts/{id}` (a post opened whole, with its reactions),
  `GET /social/timeline/user/{id}` (the profile's Posts and Replies tabs),
  `GET /billing/scrip/balance` and `POST /user/logout`. A new account is `GET /invite/mode` and
  `POST /user/register`, and its address is verified with `POST /email/verify/send` and
  `POST /email/verify`. A new post's files go up as the web
  app sends them: `POST /social/files` (multipart), or for one over 8 MiB the resumable upload
  (`POST /social/files/resumable`, a `PATCH` per chunk at its `Upload-Offset`, then
  `POST .../complete`), and the post names them in `attachment_ids`. Dislike is
  `POST`/`DELETE /social/posts/{id}/dislike`, and the content filter
  `GET`/`PUT /social/settings/read-level`. The Calls tab is `GET`/`PUT /calls/policy` and
  `GET /social/blocks`, and Block and Unblock are `POST`/`DELETE /social/block/{id}`, with
  `GET /social/block/check/{id}` on another's profile. A call is `GET /calls/config`,
  `GET /calls/keys`, `POST /calls`, `POST /calls/{id}/accept`, `/decline`, `/leave` and `/token`,
  with TX.WTF's call events (`call.ringing`, `call.updated`, `call.answered_elsewhere`,
  `call.ended`) on the live socket's `events.user.<id>`. For an administrator, the
  Admin view uses `GET /user/list`, `PUT /user/update`, `PUT /group/user/sysadmin`, `/group/...`,
  `/perms/...`, `/invite/...`, `/site/...`, `GET /logs/`, `GET`/`PUT /email/settings`,
  `GET`/`PUT /admin/federation/settings` and the traffic admin API:
  `GET /admin/traffic/live`, `/admin/traffic/series` and `/admin/traffic/top`, the
  `traffic.live` channel on `/ws/events`, `GET`/`PUT /admin/traffic/country-policy` and
  `GET`/`PUT /admin/traffic/public` (see [ui/admin.ari](share/nicotina/ui/admin.ari)). An
  account that may see the traffic without being an administrator (txwtf's site_admin group) is
  found by `GET /perms/user` and `GET /perms/codes`. Stats, for anyone, is `GET /stats/public` (see
  [ui/stats.ari](share/nicotina/ui/stats.ari)). The stub in `tests/` follows
  [tx.wtf's schema](https://tx.wtf/openapi.json) (txwtf 0.4.0), and the errors tx.wtf
  answers that the schema doesn't list (401 `Not authenticated` without a token);
- from M1, the `/ws/events` WebSocket for live updates, and OIDC sign-in (instances
  support public PKCE clients and loopback redirects).

## Known gaps

- The call window's title is "Call", not the person's or group's name: libcvc 4.0.21's
  `call_window` takes its title as a fixed argument, and an include can't bind one. Who you are
  calling is on the status line ("Call with Grace Hopper: connecting..."), and each member's tile
  names them once they are in.

- The password field is masked (`password: true`, transfix/libcvc#906), but
  what you type still passes through the document's state until it is sent; the document
  clears it then. A host-held secret field, which would keep it out of state altogether, is
  still to come in libcvc. An older host ignores `password:` and shows the text.
- A form's first field has the focus when it opens (`autofocus: true`, transfix/libcvc#906).
  An older host gives it none; press Tab to reach it.
- The spinner beside "Signing in...", "Refreshing..." and the like needs libcvc's `spinner`
  widget (libcvc 3.7.6 and later). A host without it shows the text alone.
- Pictures show where the host can show a picture from a URL (libcvc 3.7.9 and later, the optional
  capability `image.url`). They are the profile's avatar (round) and header image, the cards' author avatars and
  first picture, and each picture of a post opened whole. txwtf's media URLs (`/uploads/...`,
  `/static/...`) need no sign-in. Elsewhere they are placeholders: the profile's banner is the
  plain colour the web app shows without a header image and its avatar a frame with the
  initials, and a card's avatar is the initials.
- Video and audio play in a card (its first one) and in a post opened whole, with their
  controls (Play/Pause, seek, Mute), where the host has a player (the optional capability
  `media.player`): `arigl` and `ari-media` built with FFmpeg (libcvc 3.7.9 and later). The
  packages on cvcpkg.org have no player yet (arigl was built without FFmpeg, and ari-media isn't
  published); transfix/libcvc#1023 fixes both for the next release. The plain `ari` has none.
  Elsewhere each is a row
  naming it (its kind, file name, size and alt text), and a post opened whole shows its URL. A
  video avatar or banner (the web app plays `.mp4`, `.webm`, `.mov` and `.m4v` ones as muted
  loops) keeps its placeholder, since `video:` always has its controls, and an animated GIF or
  WebP shows its first frame.
- Where the host has `background:` (libcvc 3.7.9 and later), the profile card and window have
  the account's card and page pictures behind them, dimmed as the web app dims them. In a
  terminal the card's is half-blocks behind its text; the window's shows in a window (ImGui) only.
- The feed's header scrolls away with its cards: Ariadne has no scrolling region inside a window
  yet, so the whole window scrolls.
- "In browser" (open a post in the web app) needs libcvc's `open-url` (libcvc 3.7.6 and later).
  Without it, the post's URL is shown instead.
- A post's text is rich text where the host draws it (the optional capability `text.runs`,
  transfix/libcvc#1180, in the libcvc release after 3.7.13): bold, italic and code as the post
  has them, its paragraphs on lines of their own, and its mentions, hashtags and URLs links,
  wrapped to the card's width (three lines on a card). A hashtag's link opens its posts, a
  mention's the account's profile, a link to a post here the post. Any other link is copied
  (Copy link), never opened in a browser. In a terminal each link is a Tab stop and Enter
  follows it. An older host shows the text as plain lines, as before.
- Attach on a new post needs libcvc's `file-pick` and `http-upload` (transfix/libcvc#1190,
  not released yet). The file is the host's: the document holds a handle and the host reads and
  sends the file, so its bytes never pass through the document's state. `arigl` asks with the
  system's file dialog, a browser page with its own picker, and `ari` (FTXUI and tvision) with
  an Open file window in the terminal: type a name or a path, then Enter. Without them a post
  is text only, and the view says so.
- The main window's picker (libcvc 4.0.16) sends the shell a file with your sign-in, and
  4.0.16's shell fetches it with its own credentials. libcvc's SH18b takes those to be the
  catalog application's, but a catalog entry with a credential store of its own (as
  `bin/nicotina` runs nicotina) keeps the session where that shell's main window doesn't look,
  so the shell shows its colour and says the picture needs your sign-in. The fix, fetching with
  the store of the application that set the picture, is in progress in libcvc after 4.0.16;
  `tests/shell.sh` checks the fetch there and skips it on 4.0.16. The picker's tiles use the
  files' public `/uploads` URLs, since an `image:`'s `auth:` is a fixed name and a site's
  credential is named per site.

## Layout

```
share/nicotina/        main.ari and ui/*.ari: the documents
bin/                   nicotina (POSIX sh) and nicotina.cmd (Windows): the launchers
web/                   ariadne.config.json for the browser pages
deploy/cyberpcangel/   what the cyberpcangel.com payload is made of (cy-pca/ops deploys it)
tests/                 run.sh and the stub TX.WTF instance
recipe/                the cvcpkg recipe (M4)
docs/ROADMAP.md        milestones and the libcvc features each one needs
```

## License

MIT. See [LICENSE](LICENSE). The Ariadne hosts and libcvc are LGPL-2.1 and
are installed separately through cvcpkg.
