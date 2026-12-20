#!/usr/bin/env python3
"""A stub TX.WTF instance for nicotina's tests: just the endpoints M0 uses.

Python stdlib only. It answers with the shapes of the live API's schema
(https://tx.wtf/openapi.json, txwtf 0.4.0, browsable at https://tx.wtf/docs),
and with the errors tx.wtf answers that the schema doesn't list:

  POST /user/login           {username, password, expire_delta} -> LoginResponse, or a
                             LoginChallengeResponse for an account with 2FA,
                             or 400 {"detail": "Access denied! (...)"}
  POST /user/login/2fa       {challenge, code} -> LoginResponse, or 400
  POST /user/logout          Bearer -> {"message": ...}; the token stops working
  GET  /.well-known/openid-configuration  -> {issuer}: https://localhost (TX.WTF's without a
                             local domain), or what POST /stub/issuer {issuer} set
  POST /guest/challenge      -> {challenge, expires_in: 60}: single use
  POST /guest/login          {device_key, challenge, signature} -> LoginResponse for the key's
                             guest (made on first use: guest-<12 hex>, is_guest), its Ed25519
                             signature of "txwtf-guest-v1\0" + issuer + "\0" + challenge checked;
                             else 401 GuestLoginRefused. A guest gets a 403 GuestNotAllowed on
                             every route but GUEST_ROUTES' (GET /user/, logout, /ws/ticket, DMs)
  GET  /user/                Bearer -> UserProfileResponse (the signed-in user), with the
                             avatar, header and card image URLs txwtf resolves (/uploads/...,
                             or its default avatar under /static/), emblems, presence and groups
  GET  /billing/scrip/balance  Bearer -> ScripBalanceResponse
  GET  /social/timeline/user/{id}?include_replies=&limit=&offset=
                             Bearer -> TimelineResponse: that user's posts, newest first
  GET  /social/timeline/home?limit=&before_id=&mode=, /social/timeline/public?...
                             Bearer -> TimelineResponse: the posts of the people the user
                             follows (ada follows three authors; grace no one), or everyone's,
                             newest first, paged by before_id. Their attachments are pictures,
                             a video, a recording and a PDF; one post is a repost, one is paid
                             for and withheld, one has a custom and a standard emoji (its
                             content_html renders them as txwtf does)
  GET  /social/posts/{id}    Bearer -> PostResponse, with its reactions_summary
  POST/DELETE /social/posts/{id}/dislike  Bearer -> {message, post_id, disliked}: a private
                             thumbs-down, which clears the user's like (and a like clears it)
  DELETE /social/posts/{id}  Bearer: the author's own post, or for an administrator anyone's
                             (as txwtf does from atx-crypto-club/txwtf#324); else 403
                             "... (PostAccessDenied)"
  GET/PUT /calls/policy      Bearer: the user's own call and DM rules, as txwtf's
                             (txwtf/core/call_policy.py): {from, anonymous, countries_mode,
                             countries, in_call, dms: {guests}}; a PUT names any of them, a bad
                             value is a 400 with txwtf's words
  GET  /calls/config, /calls/keys  no login: {enabled, allow_anonymous, relay_url, max_members}
                             (what POST /stub/calls set), and the call key set, a JWK Set
  POST /calls                Bearer, {conversation_id, video} -> the call (txwtf/core/calls.py's
                             view: id, conversation_id, group, creator_id, video, state,
                             members [{id, name, username, guest, state}], ...) and created: a
                             live call in the conversation is that one, created false. Refused
                             as POST /stub/calls {refuse} says: 403 CallUnavailable, 409
                             CallBusy or 429
  POST /calls/{id}/accept    Bearer, {device_key, media} -> {call, token, relay_url, expires};
                             a key not 43 characters of base64url is a 422, an ended call a
                             409 CallEnded. /decline and /leave -> the call; /token -> a new
                             token as accept's, or (POST /stub/calls {token_refuse: 409}) 409
                             CallEnded. A guest may call (TX.WTF's guest routes list /calls)
  POST /stub/calls {enabled, relay_url, refuse, token_refuse, answer_relay_url, relay_drop,
                    accept_refuse}   (tests only) how calls answer: answer_relay_url, the relay
                             accept and /token name (else relay_url); relay_drop, /stub/relay
                             closing each link at once; accept_refuse "device", "other" or
                             "bare", accept's 409 CallBusy with TX.WTF's "You're in this call on
                             another device", "Leave your other call first", or no words
  POST /stub/group {name, owner, members}  (tests only) a group conversation of those usernames
  GET  /stub/relay           a WebSocket taken and never answered: a relay_url where a call
                             stays connecting
  GET  /social/blocks        Bearer: {blocked_users: [{id, blocked_id, blocked_username,
                             blocked_name, blocked_avatar_url, reason, created_at}], ...}
  POST/DELETE /social/block/{id}  Bearer: block or unblock that user (txwtf's answers);
                             GET /social/block/check/{id} -> {is_blocked}
  GET/PUT /social/settings/read-level  Bearer, {read_level} -> {read_level, ...}: the user's
                             content filter (default -3, clamped to -100..100). The timelines
                             leave out posts scored (likes less dislikes) below it, but never
                             the user's own
  GET  /user/by-username/{name}
                             Bearer -> {id, username, name, avatar_url}: who a mention names
  POST /social/posts         Bearer, PostCreate -> PostResponse: a post, a reply or a repost;
                             attachment_ids attaches files the user uploaded
  POST /social/files         Bearer, multipart/form-data with the file in part "file"
                             -> FileUploadResponse
  POST /social/files/resumable  Bearer, {filename, total_size, mime_type} -> {upload_id,
                             offset, chunk_size, total_size}: a resumable upload, as txwtf's
  PATCH /social/files/resumable/{id}  Bearer, Upload-Offset: N, the chunk as the body ->
                             {upload_id, offset, total_size}; 409 with the server's own
                             Upload-Offset when N is not where the upload is
  GET  /social/files/resumable/{id}   Bearer -> {upload_id, offset, total_size}
  POST /social/files/resumable/{id}/complete  Bearer -> FileUploadResponse (409 if short)
  GET  /social/files/search?mime_type_prefix=&search=&limit=&offset=
                             Bearer -> {files, total_count, limit, offset}: the user's own files,
                             newest first, as txwtf's search_files lists them (each with its
                             /uploads url and its content_url by id). ada has LIBRARY's 20
                             pictures (one of them encrypted) and 3 videos; no one else has any
  GET  /social/files/{id}/content
                             a LIBRARY file's bytes, to its owner's token only (they're private,
                             so with no token or another's, 404 as txwtf answers)
  GET  /social/emojis/12/image
                             no auth: the custom emoji :gear:'s picture
  GET  /site/title, /site/description, ... (public); the admin routes (users, groups, invite
                             codes, site settings, the system log) are in tests/stub_admin.py
  GET  /uploads/..., /static/img/...
                             no auth (as txwtf's /uploads mount): a small PNG drawn here, the
                             same picture for the same path, or a recording from
                             tests/fixtures (engine.mp4, lecture.ogg), or a file uploaded
                             here (/uploads/attached/{id}/{name}); 404 for a path nothing
                             names

Direct messages (ConversationResponse, DMResponse), and the end-to-end encrypted ones as
txwtf/api/e2ee.py keeps them: opaque ciphertext and per-recipient wrapped keys, never a key
it could open them with:

  GET  /social/dm/conversations            Bearer -> the user's conversations, latest first
  POST /social/dm/conversations?other_user_id=N
                                           -> the 1:1 conversation with N, made if need be
  GET  /social/dm/conversations/{id}/messages?limit=&before_id=
                                           -> DMResponse list, newest first ([] once encrypted)
  POST /social/dm/conversations/{id}/messages {content}  -> DMResponse (409 once encrypted)
  POST /social/dm/conversations/{id}/read  -> {"message": ...}
  POST /e2ee/keys, POST /e2ee/keys/one-time, GET /e2ee/keys/me, GET /e2ee/keys/{username}
                                           the key directory (a bundle consumes a one-time key)
  PUT, GET, DELETE /e2ee/backup            the passphrase-wrapped backup, opaque
  POST /e2ee/dm/conversations/{id}/encrypt, POST and GET /e2ee/dm/conversations/{id}/messages

ada's conversations: 900 with grace (plaintext, three messages), 901 with charles (encrypted on
a device that isn't here: ciphertext with no envelope for ada), 902 with mary (encrypted, empty:
a peer script, tests/e2ee_peer.js, writes in it).

ivy's: 903 with grace (plaintext, one message). Right after ivy first asks for her conversations,
grace writes her another, with a custom emoji (:gear:) and a standard one (:coffee:) in its
content_html: a message that comes while the client runs, for its tray's mail icon and the host's
notification feed (transfix/libcvc#1241).

Live updates, as txwtf's /ws routes (txwtf/api/websocket.py):

  POST /ws/ticket                    Bearer -> {ticket: "wst_...", expires_in: 30}, single use
  GET  /ws/events?channels=&ticket=  a WebSocket: {"type": "connected", channels, user_id}, the
                                     channels asked for that are the user's own
                                     (notifications.user.<id>, events.user.<id>), then each event as
                                     txwtf sends it, TxEvent.to_dict(): {event_type, category,
                                     channel, data, user_id, target_user_ids, metadata, ...}, with
                                     no "type" key; "pong" to a ping; a
                                     refused ticket closes with 4001. {"type": "subscribe",
                                     "channel": "traffic.live"} from an account that held
                                     StatsTrafficView at connect (ada, mary): "subscribed", then
                                     {"type": "traffic.live", "data"} (stub_admin's TRAFFIC_LIVE)
                                     at once and every 10 s, the permission checked at each; gone,
                                     {"type": "unsubscribed", channel, "reason": "permission"} and
                                     no more. From anyone else, {"type": "error", "message":
                                     "Channel not allowed: traffic.live"}. "unsubscribe" stops it
  POST /stub/push {type, from, conversation_id, text, typed}   (tests only) a notification for
                                     ada now, pushed to her sockets on notifications.user.1: type
                                     direct_message also puts the text in the conversation, from
                                     that user; typed true adds "type": "event", as this stub's
                                     frames had before
  POST /stub/event {event_type, category, data, user}   (tests only) any event for ada (or
                                     user) now, on her events.user.<id>, to her sockets that
                                     hold that channel: the call events too, data as
                                     txwtf/core/calls.py's
  POST /stub/drop                    (tests only) every socket closed (1001), as a restart would
  POST /stub/traffic {pause, deny, push, fail_series}   (tests only) traffic.live: pause true
                                     holds the pushes (false lets them go); deny, a username
                                     whose StatsTrafficView is gone ("" none); push true, each
                                     subscribed socket's next push now; fail_series N, the next
                                     N GET /admin/traffic/series a 500, as a site that failed

Notifications and the custom emoji list:

  GET  /notifications/, GET /notifications/count, POST /notifications/viewed (all of ada's),
  POST /notifications/{id}/viewed (one), Bearer
  GET  /social/emojis?limit=&offset=      Bearer -> {emojis, total, limit, offset}: :gear:

Mail (txwtf/api/mailbox.py's /mail routes: mailboxes, folders, messages, send, save-to-files)
is in tests/stub_mail.py; --mail-api next adds the routes nicotina's Mail view proposes.

A new account, and an email address verified:

  POST /user/register        {username, password, verify_password, name, email, invite_code}
                             (no auth) -> the User; 400 "message (Code)" as txwtf's
                             register_user refuses one: InviteRequired (sign-up invite-only:
                             stub_admin's mode), InvalidInviteCode, PasswordMismatch,
                             PasswordTooShort (under 8), EmailExists, InvalidIdentifier,
                             UsernameExists. It signs in with its own password; its token is
                             new_token(username), its address unverified
  GET  /invite/mode, GET /invite/validate/{code}   public: {invite_only}, {valid, error}

The site's public traffic figures (cy-pca/txwtf's TA7, txwtf/api/public_stats.py):

  GET  /stats/public         no auth -> PublicStatsResponse: requests a second (over the last
                             minute, hour and day, and today's busiest minute), live connections
                             and users online, the countries with the most requests over the
                             last day and week with the regions (US-TX ...) among them, and
                             requests a day for 30 days; the same figures each run, the days
                             counted back from today. A section hidden is null; turned off, 404
                             "Public stats are turned off". min_clients and max_countries are
                             what PUT /admin/traffic/public last set (stub_admin.py)
  POST /stub/public-stats    {enabled, hidden_sections, refuse}: what /stats/public shows from
                             now on, as an administrator sets it (PUT /admin/traffic/public);
                             refuse: a country code, and it answers as txwtf's country policy
                             refuses a request from there (403 CountryRefused, Cache-Control:
                             no-store), and so do the /admin/traffic/ routes
  POST /stub/traffic         {pause}: (tests only) the traffic.live pushes held (true) or let go
                             again (false), as a socket whose pushes stopped coming
  POST /email/verify/send    Bearer -> {success, message}: the code (VERIFY_CODE) "sent"; the
                             log says to whom
  POST /email/verify         Bearer, {code} -> {success, message}, or 400 "Invalid
                             verification code (InvalidInput)"; then GET /user/ says
                             email_verified. mary's address starts unverified, the rest verified

Accounts (password "correct horse" for all of them):

  ada    plain sign-in
  grace  emailed second factor; the code is 123456
  linus  signs in, but force_password_change is set
  mary   a display name too long for the client's header; her profile takes 3 s, so the
         client's spinner can be watched turning
  slowpoke
         a profile that takes 12 s, longer than `ari snapshot` waits (resumed only)
  bob@peer.example
         a brokered account, named as txwtf names one: <user>@<home domain>. Like a real
         one it has no password here (resumed only)

  eve, ivy
         the emailed second factor too (codes 654321 and 765432): the accounts the admin tests
         disable, enable and turn two-step sign-in off for, one for each terminal backend (no
         API turns the second factor back on)

ada is the instance's administrator (is_admin): the admin routes answer her alone. mary is in
txwtf's site_admin group (StatsTrafficView, no is_admin): the traffic's live, series and top
answer her too, and her GET /perms/user lists the permission.

The instance may sit below a path (--instance http://host:port/txwtf): a route matches from
the first of its known top-level segments (/user/, /billing/, /social/, /uploads/, /static/).

Without an Authorization header a request gets 401 {"detail": "Not
authenticated"}, and with a token the server doesn't know (expired, signed out,
forged) 401 {"detail": "Invalid token (InvalidTokenSignature)"}: what tx.wtf
answers.

The tokens are fixed so a test can look for them in output: no output of the
client may ever contain one. The server itself never prints a token or a
password. Its log (--log FILE) is one JSON object a line, with the method,
path, status and whether the request carried a valid bearer token; an upload's
file, once whole, gets a line of its own with its name, size and sha256.

  python3 stub_txwtf.py --port 0 --port-file PORTFILE --log LOG

For tests/shell.sh (nicotina in an Ariadne shell): --apps DIR serves DIR's files at
GET /apps/NAME, public, an .aria as application/vnd.cvc.aria+zip and an .html as a page, as a
site serves an application's download; --post-html-file FILE puts a post of charles's at the top
of the home feed once FILE exists, its text FILE's HTML (a link to one of them, which the test can
write once it knows the stub's port).

For a browser page at the site's own origin, as thistledown serves its web client beside TX.WTF:
--web DIR serves DIR's tree at GET /web/PATH (a page, its scripts, its wasm, its documents).

For a feed heavy with pictures (tests/web_media.py): --media-feed DIR puts the posts DIR/feed.json
lists at the top of the home feed, [{"author": ..., "content": ..., "pictures": [NAME, ...]}],
each picture an attachment at /uploads/feed/NAME served from DIR as txwtf's /uploads mount
serves a file (Starlette's StaticFiles: an ETag and a Last-Modified, no Cache-Control). Where
DIR has NAME's preview (STEM.preview.jpg or .png), the attachment's preview_url names it, as txwtf
gives one for a picture over 1 MB.
"""

import argparse
import base64
import datetime
import html
import hashlib
import json
import os
import queue
import re
import secrets
import select
import struct
import sys
import threading
import time
import uuid
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, unquote

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # python -I leaves it out
import stub_admin  # noqa: E402
import stub_mail  # noqa: E402

PASSWORD = "correct horse"
NO_LIVE = False  # --no-live
APPS = None  # --apps DIR: GET /apps/NAME serves DIR/NAME
POST_HTML_FILE = None  # --post-html-file FILE: charles's post at the top of the feed, once it exists
WEB = None  # --web DIR: GET /web/PATH serves DIR/PATH
CORS = False  # --cors: answer pages on other origins (Access-Control-Allow-Origin, preflights)
WEB_CSP = None  # --web-csp POLICY: the Content-Security-Policy the page is served with (--web)
MEDIA_FEED = None  # --media-feed DIR: DIR/feed.json's posts at the top of the home feed
WEB_TYPES = {".html": "text/html; charset=utf-8", ".js": "text/javascript", ".css": "text/css",
             ".wasm": "application/wasm", ".json": "application/json", ".ari": "text/plain",
             ".policy": "text/plain", ".png": "image/png", ".svg": "image/svg+xml"}


def post_from_file():
    """--post-html-file: once its file exists, its HTML becomes a post of charles's at the top of
    the home feed (once; the caller holds the state's lock)."""
    global POST_HTML_FILE
    if POST_HTML_FILE and os.path.isfile(POST_HTML_FILE):
        with open(POST_HTML_FILE, encoding="utf-8") as f:
            html = f.read().strip()
        POST_HTML_FILE = None
        FEED.insert(0, post("charles", 390, "2026-10-31T09:00:00", html, None, (0, 0, 1, 12)))
TOP_LEVEL = ("/user/", "/billing/", "/social/", "/uploads/", "/static/", "/notifications", "/ws/",
             "/stub/", "/guest/", "/.well-known/",
             "/search/", "/site/", "/group/", "/invite/", "/logs/", "/perms/", "/e2ee/",
             "/mail/", "/stats/")
TWO_FACTOR_CODE = "123456"
CHALLENGE = "Q9mUj4Z1x0bR7nVt2LcYw8sDp3HkGfA5"
# Each account with the second factor: its challenge and its emailed code.
CHALLENGES = {"grace": (CHALLENGE, TWO_FACTOR_CODE),
              "eve": ("Ev7nTq2LmW9xKc4RbY1sZd8HgJ3pFa6U", "654321"),
              "ivy": ("Iv4wPn8QaT2mZr6YcB9kLd3HsX7gFj1E", "765432")}

# JWT-shaped, as txwtf's are. Tests import these to scan output for them.
TOKENS = {
    "ada": "eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyX2lkIjoxLCJ1dWlkIjoiYWRhIn0.c3R1Yi1zaWctYWRhLW5pY290aW5h",
    "grace": "eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyX2lkIjoyLCJ1dWlkIjoiZ3JhY2UifQ.c3R1Yi1zaWctZ3JhY2Utbmljbw",
    "linus": "eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyX2lkIjozLCJ1dWlkIjoibGludXMifQ.c3R1Yi1zaWctbGludXMtbmljbw",
    "mary": "eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyX2lkIjo0LCJ1dWlkIjoibWFyeSJ9.c3R1Yi1zaWctbWFyeS1uaWNvdGluYQ",
    "bob@peer.example": "eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyX2lkIjo1LCJ1dWlkIjoiYm9iIn0.c3R1Yi1zaWctYm9iLXBlZXItZXhhbXA",
    "slowpoke": "eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyX2lkIjo2LCJ1dWlkIjoic2xvdyJ9.c3R1Yi1zaWctc2xvd3Bva2UtbmljbwA",
    "eve": "eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyX2lkIjo5LCJ1dWlkIjoiZXZlIn0.c3R1Yi1zaWctZXZlLW5pY290aW5hLWFk",
    "ivy": "eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyX2lkIjoxMCwidXVpZCI6Iml2eSJ9.c3R1Yi1zaWctaXZ5LW5pY290aW5hLWFk",
}
# A well-formed token this server never issued: a session that has expired.
STALE_TOKEN = "eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyX2lkIjoxLCJ1dWlkIjoib2xkIn0.c3R1Yi1zaWctZXhwaXJlZC10b2tlbg"


def new_token(username):
    """The token of an account made here (POST /user/register): JWT-shaped, from its name, so a
    test can scan output for it as for TOKENS'."""
    tail = base64.urlsafe_b64encode(("stub-sig-new-" + username).encode()).decode().rstrip("=")
    return "eyJhbGciOiJIUzI1NiJ9.eyJuZXciOiJhY2NvdW50In0." + tail


def token_of(username):
    return TOKENS.get(username) or new_token(username)


# The code an email verification sends (POST /email/verify/send), for every account.
VERIFY_CODE = "246810"
IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_-]{0,30}$")

USERS = {
    "ada": {
        "id": 1,
        "name": "Ada Lovelace",
        "email": "ada@example.org",
        "description": "Writes notes on the analytical engine. Prefers punched cards to paper tape.",
        "post_count": 42,
        "created_time": "2025-03-01T12:34:56.789012",
        "login_2fa_email_enabled": False,
        "force_password_change": False,
        "balance": "1234.5678900000",
        "runway_days": 41,
        "cents": 123457,
        "groups": ["users", "analysts"],
        # Her own pictures, as txwtf resolves uploaded files (/uploads/<storage key>).
        "avatar_url": "/uploads/u1/avatar-3f9c.png",
        "header_image_url": "/uploads/u1/header-77a1.png",
        "card_image_url": "/uploads/u1/card-0b2e.png",
        "profile_bg_url": "/uploads/u1/bg-5d2e.png",
        "is_admin": True,
        "emblems": [{"emblem_type": "verified", "name": "Verified", "icon": "fa-check-circle",
                     "color": "#3e8ed0"}],
        "status": "online",
        "view_count": 1234,
        "country": "GB",
    },
    "grace": {
        "id": 2,
        "name": "Grace Hopper",
        "email": "grace@example.org",
        "description": None,
        "post_count": 7,
        "created_time": "2025-06-09T08:00:00",
        "login_2fa_email_enabled": True,
        "force_password_change": False,
        "balance": "25.0000000000",
        "runway_days": None,
        "cents": 2500,
        "groups": ["users"],
    },
    "mary": {
        "id": 4,
        "name": "Mary Kenneth Keller of the University of Wisconsin-Madison",
        "email": "mary@example.org",
        "description": None,
        "post_count": 1,
        "created_time": "2025-12-01T10:00:00",
        "login_2fa_email_enabled": False,
        "force_password_change": False,
        "balance": "3.5000000000",
        "runway_days": 2,
        "cents": 350,
        "groups": ["users"],
        "profile_delay": 3.0,
        "email_verified": False,
    },
    "slowpoke": {
        "id": 6,
        "name": "Slow Poke",
        "email": "slowpoke@example.org",
        "description": None,
        "post_count": 0,
        "created_time": "2026-03-03T03:03:03",
        "login_2fa_email_enabled": False,
        "force_password_change": False,
        "balance": "1.0000000000",
        "runway_days": None,
        "cents": 100,
        "groups": [],
        "profile_delay": 12.0,
    },
    "bob@peer.example": {
        "id": 5,
        "name": "Bob",
        "email": "fedauth-0123456789abcdef01234567@peer.example.invalid",
        "description": "Signs in from his home instance.",
        "post_count": 3,
        "created_time": "2026-02-02T02:02:02",
        "login_2fa_email_enabled": False,
        "force_password_change": False,
        "shadow": True,
        # a video avatar, which txwtf's web app plays as a muted loop
        "avatar_url": "/uploads/u5/avatar-loop.mp4",
        "balance": "0E-10",
        "runway_days": None,
        "cents": 0,
        "groups": ["users"],
    },
    "eve": {
        "id": 9,
        "name": "Eve Example",
        "email": "eve@example.org",
        "description": None,
        "post_count": 0,
        "created_time": "2026-04-01T08:00:00",
        "login_2fa_email_enabled": True,
        "force_password_change": False,
        "balance": "0E-10",
        "runway_days": None,
        "cents": 0,
        "groups": ["users"],
    },
    "ivy": {
        "id": 10,
        "name": "Ivy Lane",
        "email": "ivy@example.org",
        "description": None,
        "post_count": 0,
        "created_time": "2026-04-02T08:00:00",
        "login_2fa_email_enabled": True,
        "force_password_change": False,
        "balance": "0E-10",
        "runway_days": None,
        "cents": 0,
        "groups": ["users"],
    },
    "linus": {
        "id": 3,
        "name": "Linus",
        "email": "linus@example.org",
        "description": "",
        "post_count": 0,
        "created_time": "2026-01-01T00:00:00",
        "login_2fa_email_enabled": False,
        "force_password_change": True,
        "balance": "0E-10",
        "runway_days": 0,
        "cents": 0,
        "groups": [],
    },
}


# Each account's posts, newest first: (id, created_at, content, reply_to_id, counts). counts are
# replies, reposts, reactions and views. Content is what txwtf stores: plain text, or the rich
# editor's HTML.
POSTS = {
    "ada": [
        (107, "2026-10-30T09:15:00", "Finished the notes on Menabrea's paper. Note G is the long one.",
         None, (2, 1, 5, 40)),
        (106, "2026-10-29T18:02:00", "Agreed: the engine might compose music, given the rules of harmony.",
         90, (0, 0, 3, 12)),
        (105, "2026-10-28T11:30:00",
         "<p>The <strong>Analytical Engine</strong> weaves algebraic patterns just as the "
         "Jacquard loom weaves flowers &amp; leaves.</p>", None, (4, 2, 9, 77)),
        (104, "2026-10-27T16:45:00", "The engine's mill, drawn from the plans.", None, (1, 0, 2, 30)),
        (103, "2026-10-26T08:00:00", "Bernoulli numbers, step by step, in a table anyone can follow.",
         None, (0, 1, 1, 19)),
        (102, "2026-10-25T21:10:00", "Thank you, Mr. Babbage.", 80, (0, 0, 1, 8)),
        (101, "2026-10-24T07:00:00", "Hello, TX.WTF.", None, (3, 0, 6, 51)),
        (100, "2026-10-23T23:59:00", "Testing, testing.", None, (0, 0, 0, 4)),
    ],
}


# Authors in the feed who are not accounts here: no password, no token.
AUTHORS = {
    "charles": {"id": 7, "name": "Charles Babbage", "avatar_url": "/uploads/u7/avatar-c4b1.png",
                "status": "busy", "country": "GB"},
    # a video avatar, which txwtf's web app plays as a muted loop
    "alan@peer.example": {"id": 8, "name": "Alan Turing", "status": "online", "country": "GB",
                          "avatar_url": "/uploads/u8/avatar-loop.webm"},
}

# Attachments, as txwtf lists them (get_post_attachments): a mime type, never a kind, and
# root-relative /uploads URLs that need no sign-in. FILES holds what /uploads serves for each.
FIXTURES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "fixtures")
FILES = {
    "/uploads/media/engine-diagram.png": ("image/png", None),
    "/uploads/media/moth.png": ("image/png", None),
    "/uploads/media/relay-70.png": ("image/png", None),
    "/uploads/media/log-book.png": ("image/png", None),
    "/uploads/media/engine.mp4": ("video/mp4", "engine.mp4"),
    "/uploads/u5/avatar-loop.mp4": ("video/mp4", "engine.mp4"),  # bob's avatar: a video
    "/uploads/u8/avatar-loop.webm": ("video/webm", "engine.mp4"),  # alan's: a video too
    "/uploads/media/lecture.ogg": ("audio/ogg", "lecture.ogg"),
    "/uploads/media/cobol-notes.pdf": ("application/pdf", b"%PDF-1.4\n% nicotina test\n%%EOF\n"),
}


# ada's own files (GET /social/files/search, /social/files/{id}/content): the pictures and videos
# nicotina's main-window picker lists, newest first. Ids count down from 812 as they get older; one
# picture is end-to-end encrypted (its bytes would be ciphertext), which the picker leaves out.
LIBRARY_PICTURES = [
    "harbour-dusk", "kitchen-window", "moth-wing", "loom-cards", "garden-steps", "bridge-fog",
    "diary-scan", "tide-pool", "lamp-post", "rooftops", "orchard", "snow-field", "workbench",
    "harbour-noon", "river-bend", "market-day", "clock-face", "attic-light", "fern", "pier",
]
LIBRARY_VIDEOS = ["waves", "engine-run", "night-drive"]
LIBRARY = []
for _n, (_name, _mime) in enumerate(
        [(v + ".mp4", "video/mp4") for v in LIBRARY_VIDEOS[:2]]
        + [(p + ".png", "image/png") for p in LIBRARY_PICTURES[:10]]
        + [(LIBRARY_VIDEOS[2] + ".mp4", "video/mp4")]
        + [(p + ".png", "image/png") for p in LIBRARY_PICTURES[10:]]):
    _fid = 812 - _n
    LIBRARY.append({
        "id": _fid, "owner": "ada", "original_name": _name, "mime_type": _mime,
        "url": "/uploads/library/%s" % _name, "content_url": "/social/files/%d/content" % _fid,
        "created_at": "2026-11-%02dT09:00:00" % (30 - _n), "is_encrypted": _name == "diary-scan.png"})
    FILES["/uploads/library/%s" % _name] = (_mime, "engine.mp4" if _mime == "video/mp4" else None)


def library_item(f):
    """A LIBRARY file as txwtf's search lists it (_blob_item_dict, and is_own_file)."""
    return {"id": f["id"], "original_name": f["original_name"], "mime_type": f["mime_type"],
            "file_size": 4096, "url": f["url"], "content_url": f["content_url"],
            "created_at": f["created_at"], "updated_at": f["created_at"], "description": None,
            "alt_text": None, "is_global": False, "is_private": True, "shared_with_group_id": None,
            "owner_id": USERS[f["owner"]]["id"], "purpose": None, "tags": [], "metadata": {},
            "is_encrypted": f["is_encrypted"],
            "encryption_algorithm": "x25519-xchacha20poly1305" if f["is_encrypted"] else None,
            "encryption_nonce": None, "is_own_file": True}


def search_files(user, query):
    """GET /social/files/search: the user's own files, newest first, filtered and paged."""
    prefix = query.get("mime_type_prefix", [""])[0]
    name = query.get("search", [""])[0].lower()
    try:
        limit = max(1, min(int(query.get("limit", ["50"])[0]), 200))
        offset = max(0, int(query.get("offset", ["0"])[0]))
    except ValueError:
        limit, offset = 50, 0
    found = [f for f in LIBRARY if f["owner"] == user and f["mime_type"].startswith(prefix)
             and name in f["original_name"].lower()]
    found.sort(key=lambda f: (f["created_at"], f["id"]), reverse=True)
    return {"files": [library_item(f) for f in found[offset:offset + limit]],
            "total_count": len(found), "limit": limit, "offset": offset}


def attachment(aid, path, size, alt=None):
    mime = FILES[path][0]
    return {"id": aid, "filename": path.rsplit("/", 1)[1], "mime_type": mime, "file_size": size,
            "url": path, "preview_url": None, "display_order": 0, "alt_text": alt,
            "description": None, "deleted": False}


def brief(username):
    """A post's author, as txwtf's _get_user_brief gives it: emblems carry `type` here."""
    u = USERS.get(username) or AUTHORS[username]
    return {
        "id": u["id"],
        "username": username,
        "name": u["name"],
        "avatar_url": u.get("avatar_url", DEFAULT_AVATAR),
        "status": u.get("status", "offline"),
        "is_admin": u.get("is_admin", False),
        "emblems": [{"type": e["emblem_type"], "name": e["name"], "icon": e["icon"],
                     "color": e["color"]} for e in u.get("emblems", [])],
        "last_login_country": u.get("country", "US"),
    }


def post(author, pid, created, content, reply_to=None, counts=(0, 0, 0, 0), attachments=(),
         repost=None, price=None, content_html=None):
    """A post: counts are replies, reposts, reactions and views. Content is what txwtf stores:
    plain text, or the rich editor's HTML. repost is the reposted post; price makes it a paid
    post this viewer hasn't unlocked, which txwtf withholds. content_html is what txwtf renders
    (render_content_html): given here for emoji shortcodes, else rendered from the content as
    the post is answered."""
    return {"author": author, "id": pid, "created": created, "content": content,
            "reply_to": reply_to, "counts": counts, "attachments": list(attachments),
            "repost": repost, "price": price, "content_html": content_html}


# txwtf's rendered emoji (social.py render_emoji_html): an image-backed custom emoji is served by
# GET /social/emojis/{id}/image, public; a standard one is its unicode character.
def custom_emoji_html(name, emoji_id):
    return (f'<img class="custom-emoji" src="/social/emojis/{emoji_id}/image" alt=":{name}:" '
            f'title=":{name}:" draggable="false">')


def unicode_emoji_html(name, char):
    return f'<span class="emoji" title=":{name}:">{char}</span>'


# txwtf's links in a post's text (social.py render_content_html, links.py URL_PATTERN): a mention
# links /user/NAME, a hashtag /tag/NAME, a URL itself; the text is escaped first. Plain text's
# newlines become <br>; in the rich editor's HTML only the text between tags is linked, and not
# inside an <a>, <pre> or <code>.
MENTION = re.compile(r"@(\w+)", re.UNICODE)
HASHTAG = re.compile(r"(?<!&)#(\w+(?:-\w+)*)", re.UNICODE)
URL = re.compile(r"https?://(?:(?:[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?\.)+[A-Z]{2,63}\.?|localhost|"
                 r"\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})(?::\d+)?(?:/[^\s]*)?", re.IGNORECASE)


def link_text(escaped):
    escaped = MENTION.sub(r'<a href="/user/\1" class="mention">@\1</a>', escaped)
    escaped = HASHTAG.sub(r'<a href="/tag/\1" class="hashtag">#\1</a>', escaped)
    return URL.sub(lambda m: f'<a href="{m.group(0)}" target="_blank" rel="noopener noreferrer" '
                             f'class="post-link" data-original-url="{m.group(0)}">{m.group(0)}</a>',
                   escaped)


def render_content_html(content):
    if not content:
        return ""
    if not re.search(r"<[a-zA-Z][^>]*>", content):
        return link_text(html.escape(content)).replace("\n", "<br>")
    out, skip = [], 0
    for piece in re.split(r"(<[^>]*>)", content):
        if piece.startswith("<"):
            name = piece[1:].split()[0].strip("/>").lower() if len(piece) > 2 else ""
            if name in ("a", "pre", "code"):
                skip += -1 if piece.startswith("</") else 1
            out.append(piece)
        else:
            out.append(piece if skip > 0 else link_text(piece))
    return "".join(out)


# Each account's posts, newest first.
POSTS = {
    "ada": [
        post("ada", 107, "2026-10-30T09:15:00",
             "Finished the notes on Menabrea's paper. Note G is the long one.", None, (2, 1, 5, 40)),
        post("ada", 106, "2026-10-29T18:02:00",
             "Agreed: the engine might compose music, given the rules of harmony.", 90, (0, 0, 3, 12)),
        post("ada", 105, "2026-10-28T11:30:00",
             "<p>The <strong>Analytical Engine</strong> weaves algebraic patterns just as the "
             "Jacquard loom weaves flowers &amp; leaves.</p>", None, (4, 2, 9, 77)),
        post("ada", 104, "2026-10-27T16:45:00", "The engine's mill, drawn from the plans.", None,
             (1, 0, 2, 30)),
        post("ada", 103, "2026-10-26T08:00:00",
             "Bernoulli numbers, step by step, in a table anyone can follow.", None, (0, 1, 1, 19)),
        post("ada", 102, "2026-10-25T21:10:00", "Thank you, Mr. Babbage.", 80, (0, 0, 1, 8)),
        post("ada", 101, "2026-10-24T07:00:00", "Hello, TX.WTF.", None, (3, 0, 6, 51)),
        post("ada", 100, "2026-10-23T23:59:00", "Testing, testing.", None, (0, 0, 0, 4)),
    ],
}

# The home feed: posts by the people ada follows, newest first, two pages of ten. Grace follows
# no one, so hers is empty, as txwtf's is then. The public feed has these, linus's and ada's.
FEED = [
    post("charles", 312, "2026-10-30T22:40:00",
         "The Difference Engine No. 2, working at last. #engines #brass",
         None, (5, 3, 21, 310),
         [attachment(901, "/uploads/media/engine-diagram.png", 48213, "The engine, from the side"),
          attachment(902, "/uploads/media/engine.mp4", 11142)]),
    post("grace", 311, "2026-10-30T21:05:00",
         "A ship in port is safe, but that's not what ships are built for. Sail out to sea and do "
         "new things. It's easier to ask forgiveness than it is to get permission, and the most "
         "dangerous phrase in the language is: we've always done it this way. Nanoseconds are "
         "about a foot of wire.", None, (12, 8, 64, 900)),
    post("alan@peer.example", 310, "2026-10-30T19:30:00",
         "Lecture on computable numbers, part one.", None, (2, 0, 7, 120),
         [attachment(903, "/uploads/media/lecture.ogg", 4680, "Lecture, part one")]),
    post("charles", 309, "2026-10-30T18:00:00", "", None, (0, 0, 1, 15),
         repost=post("ada", 107, "2026-10-30T09:15:00",
                     "Finished the notes on Menabrea's paper. Note G is the long one.", None,
                     (2, 1, 5, 40))),
    post("grace", 308, "2026-10-30T15:45:00",
         "<p>Found a <em>moth</em> in relay 70.</p><p>First actual case of bug being found.</p>",
         None, (9, 4, 33, 410),
         [attachment(904, "/uploads/media/moth.png", 30120, "The moth, taped into the log book")]),
    post("charles", 307, "2026-10-30T12:00:00", "Plans for the Analytical Engine, all of them.",
         None, (0, 0, 2, 40), price="5"),
    # A mention and a URL (rendered as links in its content_html): a profile here, and a link
    # nicotina copies rather than open.
    post("alan@peer.example", 306, "2026-10-29T20:00:00",
         "Can machines think? Ask @ada, or read https://example.org/computing-machinery", None,
         (40, 12, 88, 2000)),
    post("grace", 305, "2026-10-29T16:20:00", "Notes from the COBOL meeting, and the log.", None,
         (1, 0, 4, 60),
         [attachment(905, "/uploads/media/cobol-notes.pdf", 2048),
          attachment(906, "/uploads/media/relay-70.png", 31000),
          attachment(907, "/uploads/media/log-book.png", 29000)]),
    # Emoji: a custom one (a picture) and a standard one (a character), as txwtf renders them,
    # beside a time whose :50: is no shortcode.
    post("charles", 304, "2026-10-29T10:00:00", "Notes on the mill :gear: :100: at 14:50:47.",
         None, (0, 0, 1, 9),
         content_html="<p>Notes on the mill " + custom_emoji_html("gear", 12) + " "
         + unicode_emoji_html("100", "💯") + " at 14:50:47.</p>"),
    post("grace", 303, "2026-10-28T09:00:00", "Nanoseconds, in wire. #engines", None, (0, 0, 2, 14)),
    post("alan@peer.example", 302, "2026-10-27T11:00:00", "On morphogenesis.", None, (0, 0, 3, 22)),
    post("charles", 301, "2026-10-26T08:30:00", "The engine needs more #brass.", None, (0, 0, 0, 5)),
    post("grace", 300, "2026-10-25T07:15:00", "Good morning, TX.WTF.", None, (1, 0, 2, 30)),
]
FOLLOWS = {"ada": {"charles", "grace", "alan@peer.example"}}
# In the public feed only: someone ada doesn't follow.
PUBLIC_ONLY = [post("linus", 313, "2026-10-30T23:00:00", "Hello from someone you don't follow.",
                    None, (0, 0, 1, 3))]
# A post's dislikes before anyone here dislikes it (Post.dislike_count). Its score is its likes
# (Post.like_count: the hearts alone) less these; each user's timelines leave out the posts
# scored below their read level (txwtf's _read_level_condition). 301 scores -2: shown at the
# default -3, gone at -1.
DISLIKES = {301: 2}
DEFAULT_READ_LEVEL = -3
# Replies, oldest first, as GET /social/posts/{id}/replies lists them (never in a feed).
REPLIES = [
    post("grace", 314, "2026-10-30T22:50:00", "Splendid. How many digits?", 312, (1, 0, 2, 20)),
    post("ada", 315, "2026-10-30T23:05:00", "Thirty-one, and seven orders of differences.", 314,
         (0, 0, 3, 18)),
    post("alan@peer.example", 316, "2026-10-30T23:10:00", "A fine machine. #engines", 312,
         (0, 0, 1, 9)),
]
# Notifications for ada, newest first (NotificationResponse); two not yet viewed.
NOTIFICATIONS = [
    {"id": 503, "notification_type": "reply", "message": "Grace Hopper replied to your post",
     "related_id": 314, "related_type": "post", "created_at": "2026-10-30T22:50:00", "viewed": False},
    {"id": 502, "notification_type": "reaction", "message": "Charles Babbage liked your post",
     "related_id": 107, "related_type": "post", "created_at": "2026-10-30T20:00:00", "viewed": False},
    {"id": 501, "notification_type": "follow", "message": "Alan Turing followed you",
     "related_id": 8, "related_type": "user", "created_at": "2026-10-29T09:00:00", "viewed": True},
]
# A post's reactions, by emoji name, as GET /social/posts/{id} sums them (dislikes left out).
REACTIONS = {312: [{"emoji": "thumbsup", "count": 12}, {"emoji": "heart", "count": 9}],
             308: [{"emoji": "bug", "count": 30}, {"emoji": "laughing", "count": 3}]}


# ada's direct messages, oldest first (DirectMessage), by conversation.
CONVERSATIONS = [
    {"id": 900, "a": "ada", "b": "grace", "encrypted": False, "created_at": "2026-10-20T10:00:00",
     "messages": [
         ("grace", "2026-10-31T08:58:00", "Ada, did you see Charles's engine post?"),
         ("ada", "2026-10-31T09:02:00", "I did. The carry mechanism is lovely."),
         ("grace", "2026-10-31T09:10:00", "Lunch on Thursday? I'll bring the compiler notes, "
                                          "all three binders of them, and the bugs we found."),
     ]},
    {"id": 901, "a": "ada", "b": "charles", "encrypted": True, "created_at": "2026-10-22T10:00:00",
     "messages": []},
    {"id": 902, "a": "ada", "b": "mary", "encrypted": True, "created_at": "2026-10-25T10:00:00",
     "messages": []},
    {"id": 903, "a": "ivy", "b": "grace", "encrypted": False, "created_at": "2026-11-01T09:00:00",
     "messages": [("grace", "2026-11-01T09:05:00", "Welcome aboard, Ivy.")]},
]
# The message grace writes ivy right after ivy's first look at her conversations (conversation
# 903): it comes while the client runs. Its content_html as txwtf renders it (render_emoji_html).
ARRIVAL = {"conversation": 903, "sender": "grace", "at": "2026-11-01T09:30:00",
           "content": "The engine runs :gear: and the tests pass :coffee:",
           "html": "The engine runs " + '<img class="custom-emoji" src="/social/emojis/12/image" '
                   'alt=":gear:" title=":gear:" draggable="false">'
                   ' and the tests pass <span class="emoji" title=":coffee:">☕</span>'}
# 901's encrypted messages, sealed on charles's and ada's other devices: opaque here, and with no
# X3DH envelope a device without that session could start from.
SEALED_ELSEWHERE = [
    {"id": 7001, "sender": "charles", "at": "2026-10-29T12:00:00",
     "ciphertext": "c3RhbmQtaW4gY2lwaGVydGV4dCwgbm90IGEgcmVhbCBvbmU=",
     "wrapped_key": "c3RhbmQtaW4gd3JhcHBlZCBrZXk=",
     "header": "eyJkaCI6IkFBRUNBd1FGQmdjSUNRb0xEQTBPRHhBUkVoTVVGUllYR0JrYUd4d2RIaDg9IiwicG4iOjAsIm4iOjB9"},
    {"id": 7002, "sender": "ada", "at": "2026-10-29T12:05:00",
     "ciphertext": "YW5vdGhlciBzdGFuZC1pbg==", "wrapped_key": None, "header": None},
]


# What the people signed in have done since the stub started: their likes, follows and posts.
# main() makes it; post_response reads it for the viewer's own fields.
LIVE = None
# The admin side (tests/stub_admin.py): accounts disabled, admins, groups, invite codes, the
# site's settings, the system log. main() makes it.
ADMIN = None
MAIL = None  # stub_mail.Mail: the /mail routes

# /stats/public, as txwtf's public_stats computes it (PublicStatsResponse): its sections in order,
# and what POST /stub/public-stats last set (enabled, hidden_sections).
PUBLIC_SECTIONS = ("rates", "live", "countries", "daily")
PUBLIC_CONFIG = {"enabled": True, "hidden_sections": [], "refuse": "", "min_clients": 10,
                 "max_countries": 10}
# Requests in each window, and the countries over the threshold: the rest are in other.
PUBLIC_COUNTRIES = {
    "day": (86400, [("US", 41000), ("DE", 17200), ("GB", 9100), ("BR", 4300), ("JP", 2400)]),
    "week": (604800, [("US", 251000), ("DE", 120500), ("GB", 61000), ("FR", 30200),
                      ("BR", 28800), ("JP", 15100), ("CA", 9000)]),
}
# And the regions over the threshold (ISO 3166-2), each with its country: txwtf always sends the
# list, empty where none is.
PUBLIC_REGIONS = {
    "day": [("US-TX", "US", 12400), ("US-CA", "US", 9800), ("DE-BY", "DE", 4100)],
    "week": [("US-TX", "US", 70100), ("US-CA", "US", 61500), ("DE-BY", "DE", 25300),
             ("GB-ENG", "GB", 22000)],
}


def public_stats():
    """GET /stats/public's body (PublicStatsResponse) for now: its times are now's, its figures
    the same each run (a day's requests depend only on how many days ago it was)."""
    now = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)
    end = now.replace(second=now.second // 10 * 10) - datetime.timedelta(seconds=10)
    today = now.replace(hour=0, minute=0, second=0)
    shown = [s for s in PUBLIC_SECTIONS if s not in PUBLIC_CONFIG["hidden_sections"]]
    body = {"generated_at": now.isoformat(), "cache_seconds": 60, "sections": shown,
            "rates": None, "live": None, "countries": None, "daily": None}
    if "rates" in shown:
        # today's busiest minute: 09:41, or before then the last whole minute (txwtf has none in
        # the day's first 10 s; the stub always has one, so a test's figures hold at midnight)
        peak = max(today, min(today + datetime.timedelta(hours=9, minutes=41),
                              end.replace(second=0) - datetime.timedelta(minutes=1)))
        body["rates"] = {
            "end": end.isoformat(), "per_second_minute": 742 / 60,
            "per_second_hour": 30240 / 3600, "per_second_day": 80000 / 86400,
            "today_start": today.isoformat(),
            "peak_minute": {"t": peak.isoformat(), "requests": 2118, "per_second": 2118 / 60.0}}
    if "live" in shown:
        body["live"] = {"connections": 42, "users_online": 17, "online_seconds": 300}
    if "countries" in shown:
        hour = now.replace(minute=0, second=0)
        countries = {"min_clients": PUBLIC_CONFIG.get("min_clients", 10)}
        most = PUBLIC_CONFIG.get("max_countries", 10)
        for name, (span, rows) in PUBLIC_COUNTRIES.items():
            total = 80000 if name == "day" else 540000
            rows = rows[:most]
            shown_n = sum(n for _, n in rows)
            countries[name] = {
                "start": (hour - datetime.timedelta(seconds=span - 3600)).isoformat(),
                "end": now.isoformat(), "total": total,
                "countries": [{"country": c, "requests": n, "share": n / total} for c, n in rows],
                "other": {"requests": total - shown_n, "share": (total - shown_n) / total},
                "regions": [{"region": r, "country": c, "requests": n, "share": n / total}
                            for r, c, n in PUBLIC_REGIONS[name][:most]]}
        body["countries"] = countries
    if "daily" in shown:
        body["daily"] = [
            {"date": (today - datetime.timedelta(days=29 - i)).date().isoformat(),
             "requests": 52000 + 1500 * ((29 - i) % 5) + 400 * i}
            for i in range(30)]
    return body


def media_feed_posts(folder):
    """--media-feed: DIR/feed.json's posts, newest first, above the home feed's (ids from 2000)."""
    with open(os.path.join(folder, "feed.json")) as f:
        listed = json.load(f)
    out = []
    for k, p in enumerate(listed):
        atts = []
        for j, name in enumerate(p.get("pictures", [])):
            stem = name.rsplit(".", 1)[0]
            preview = next((stem + ".preview" + ext for ext in (".jpg", ".png")
                            if os.path.exists(os.path.join(folder, stem + ".preview" + ext))),
                           stem + ".preview.jpg")
            atts.append({"id": 20000 + 10 * k + j, "filename": name,
                         "mime_type": "image/png" if name.endswith(".png") else "image/jpeg",
                         "file_size": os.path.getsize(os.path.join(folder, name)),
                         "url": "/uploads/feed/" + name,
                         "preview_url": "/uploads/feed/" + preview
                         if os.path.exists(os.path.join(folder, preview)) else None,
                         "display_order": j, "alt_text": None, "description": None,
                         "deleted": False})
        out.append(post(p.get("author", "charles"), 2000 + len(listed) - k,
                        "2026-11-%02dT12:00:00" % (28 - k % 27), p.get("content", ""), None,
                        (0, 0, 0, 0), atts))
    return out


def all_posts():
    """Every post the stub knows, the ones made here first; deleted ones left out."""
    made = LIVE.made if LIVE else []
    gone = LIVE.deleted if LIVE else set()
    return [p for p in made + FEED + PUBLIC_ONLY + POSTS["ada"] + REPLIES if p["id"] not in gone]


def like_count(p):
    """Post.like_count: a post's hearts (REACTIONS's, else every reaction taken for one), and
    the ones given here."""
    base = next((r["count"] for r in REACTIONS.get(p["id"], []) if r["emoji"] == "heart"), None)
    if base is None:
        base = p["counts"][2]
    return base + sum(1 for (_, pid) in (LIVE.likes if LIVE else set()) if pid == p["id"])


def dislike_count(p):
    return DISLIKES.get(p["id"], 0) + sum(1 for (_, pid) in (LIVE.dislikes if LIVE else set())
                                          if pid == p["id"])


def read_level(username):
    return LIVE.read_level.get(username, DEFAULT_READ_LEVEL) if LIVE and username \
        else DEFAULT_READ_LEVEL


def readable(posts, viewer):
    """The posts a viewer's read level lets through: scored at it or above, or their own."""
    level = read_level(viewer)
    return [p for p in posts if like_count(p) - dislike_count(p) >= level or p["author"] == viewer]


def post_response(p, viewer=None):
    replies, reposts, reactions, views = p["counts"]
    replies += sum(1 for q in (LIVE.made if LIVE else []) if q["reply_to"] == p["id"])
    liked = bool(LIVE and viewer and (viewer, p["id"]) in LIVE.likes)
    reactions += sum(1 for (_, pid) in (LIVE.likes if LIVE else set()) if pid == p["id"])
    reposted = bool(LIVE and viewer and any(q["repost"] is p and q["author"] == viewer
                                            for q in LIVE.made))
    locked = p["price"] is not None
    disliked = bool(LIVE and viewer and (viewer, p["id"]) in LIVE.dislikes)
    # only its author is told how many dislike it, and its score
    by_viewer = viewer is not None and viewer == p["author"]
    a = brief(p["author"])
    r = p["repost"]
    return {  # PostResponse: the fields a client reads, and the required ones
        "id": p["id"],
        "user_id": a["id"],
        # txwtf withholds a locked post's content and attachments (_redact_locked_post)
        "content": f"\U0001f512 This post is locked. Pay {p['price']} scrip to unlock." if locked
        else p["content"],
        "content_html": None if locked else (p["content_html"] if p["content_html"] is not None
                                             else render_content_html(p["content"])),
        "visibility": "public",
        "reply_to_id": p["reply_to"],
        "repost_id": r["id"] if r else None,
        "thread_root_id": p["reply_to"],
        "reply_count": replies,
        "repost_count": reposts,
        "reaction_count": reactions,
        "view_count": views,
        "created_at": p["created"],
        "updated_at": None,
        "tip_count": 0,
        "tip_total_scrip": None,
        "show_tip_total": False,
        "is_paid_content": locked,
        "price_scrip": p["price"],
        "is_locked": locked,
        "unlock_count": 0,
        "revenue_scrip": None,
        "expires_at": None,
        "time_remaining_seconds": None,
        "is_ephemeral": False,
        "is_promoted": False,
        "promoted_until": None,
        "promotion_tier": None,
        "author": a,
        "user_has_reacted": liked,
        "user_has_disliked": disliked,
        "dislike_count": dislike_count(p) if by_viewer else None,
        "score": like_count(p) - dislike_count(p) if by_viewer else None,
        "user_has_reposted": reposted,
        "reactions_summary": None,  # the timeline leaves it out
        "attachments": [] if locked else p["attachments"],
        # txwtf's reposted-post brief (asoc:992): created_at an ISO string, author the same brief
        "reposted_post": {
            "id": r["id"], "user_id": brief(r["author"])["id"], "content": r["content"],
            "content_html": None, "created_at": r["created"], "author": brief(r["author"]),
            "attachments": r["attachments"], "reaction_count": r["counts"][2],
            "reply_count": r["counts"][0], "repost_count": r["counts"][1], "link_previews": None,
            "is_paid_content": False, "is_locked": False, "price_scrip": None,
        } if r else None,
        "link_previews": None,
    }


def page_of(posts, has_more, viewer=None):
    return {
        "posts": [post_response(p, viewer) for p in posts],
        "has_more": has_more,
        "next_before_id": posts[-1]["id"] if posts else None,
        "total": None,
        "feed_mode": None,
        "tag": None,
        "pinned_post": None,
    }


def user_timeline(user_id, query, viewer=None):
    """GET /social/timeline/user/{id}: offset paging, as the web app pages a profile's posts."""
    username = next((n for n, u in list(USERS.items()) + list(AUTHORS.items())
                     if u["id"] == user_id), None)
    posts = readable([p for p in all_posts() if p["author"] == username], viewer)
    if query.get("include_replies", ["true"])[0] == "false":
        posts = [p for p in posts if p["reply_to"] is None]
    limit = min(int(query.get("limit", ["20"])[0]), 100)
    offset = int(query.get("offset", ["0"])[0])
    return page_of(posts[offset:offset + limit], offset + limit < len(posts), viewer)


def tag_feed(tag, query, viewer):
    """GET /social/timeline/tag/{tag}: the posts naming #tag, newest first, offset paging."""
    want = "#" + tag.lower()
    posts = sorted((p for p in readable(all_posts(), viewer)
                    if any(w.strip(".,;:!?").lower() == want for w in p["content"].split())),
                   key=lambda p: p["id"], reverse=True)
    limit = min(int(query.get("limit", ["20"])[0]), 100)
    offset = int(query.get("offset", ["0"])[0])
    page = page_of(posts[offset:offset + limit], offset + limit < len(posts), viewer)
    page["tag"] = tag
    return page


def tag_list(query):
    """GET /social/tags: every hashtag the posts name, with its count (TagResponse)."""
    counts = {}
    for p in all_posts():
        for w in p["content"].split():
            w = w.strip(".,;:!?")
            if w.startswith("#") and len(w) > 1:
                counts[w[1:].lower()] = counts.get(w[1:].lower(), 0) + 1
    tags = [{"id": i + 1, "name": n, "slug": n, "description": None, "owner_user_id": None,
             "owner_username": None, "owner_group_id": None, "owner_group_name": None,
             "pinned_post_id": None, "post_count": c, "created_at": "2026-10-01T00:00:00"}
            for i, (n, c) in enumerate(sorted(counts.items(), key=lambda kv: (-kv[1], kv[0])))]
    limit = min(int(query.get("limit", ["50"])[0]), 100)
    offset = int(query.get("offset", ["0"])[0])
    return {"tags": tags[offset:offset + limit], "total": len(tags), "limit": limit,
            "offset": offset}


def replies_of(pid, query, viewer):
    """GET /social/posts/{id}/replies: the direct replies, oldest first."""
    rs = sorted((p for p in all_posts() if p["reply_to"] == pid), key=lambda p: p["id"])
    limit = min(int(query.get("limit", ["20"])[0]), 100)
    offset = int(query.get("offset", ["0"])[0])
    return {"replies": [post_response(p, viewer) for p in rs[offset:offset + limit]],
            "has_more": offset + limit < len(rs)}


def highlight(text, q, max_len=160):
    """A snippet as txwtf's search makes one (txwtf/core/search.py _highlight): the text
    HTML-escaped around the match, the match in <mark>."""
    if not text:
        return None
    i = text.lower().find(q.lower())
    if i == -1:
        return html.escape(text[:max_len]) + ("…" if len(text) > max_len else "")
    start, end = max(0, i - max_len // 3), min(len(text), i + len(q) + max_len // 2)
    return ("…" if start > 0 else "") + html.escape(text[start:i]) + "<mark>" + \
        html.escape(text[i:i + len(q)]) + "</mark>" + html.escape(text[i + len(q):end]) + \
        ("…" if end < len(text) else "")


def search(q, viewer, categories=""):
    """GET /search/search?q=&categories=: posts, people and hashtags whose text or name has q,
    grouped as txwtf groups them (results.<category> = {items, total}; an item's author is a
    brief), only the categories named when some are. A person's title is the username, the
    snippet a line of their name, a post's a line of its text, as txwtf's."""
    asked = {c for c in categories.split(",") if c}
    users, posts, tags = [], [], []
    for n, u in list(USERS.items()) + list(AUTHORS.items()):
        if q.lower() in n.lower() or q.lower() in u["name"].lower():
            users.append({"type": "user", "id": u["id"], "title": n,
                          "snippet": highlight(u["name"], q),
                          "avatar_url": u.get("avatar_url", DEFAULT_AVATAR),
                          "url": f"/app/profile/{u['id']}"})
    for p in sorted(all_posts(), key=lambda p: p["id"], reverse=True):
        if p["price"] is None and q.lower() in p["content"].lower():
            posts.append({"type": "post", "id": p["id"], "title": None,
                          "snippet": highlight(p["content"], q), "url": f"/app/post/{p['id']}",
                          "author": {"id": brief(p["author"])["id"], "username": p["author"]}})
    for t in tag_list({})["tags"]:
        if q.lower() in t["name"]:
            tags.append({"type": "hashtag", "id": t["id"], "title": "#" + t["name"],
                         "snippet": f"{t['post_count']} posts", "url": f"/app/tag/{t['name']}"})
    def bucket(items):
        return {"items": items[:10], "total": len(items)}
    found = {"posts": posts, "users": users, "hashtags": tags}
    return {"query": q, "results": {k: bucket(v) for k, v in found.items()
                                    if not asked or k in asked},
            "federated": {"items": []}}


def feed(username, which, query):
    """GET /social/timeline/home and /public: before_id paging (no offset), replies left out."""
    follows = LIVE.follows.get(username, set()) if LIVE else FOLLOWS.get(username, set())
    top = [p for p in all_posts() if p["reply_to"] is None]
    made = LIVE.made if LIVE else []
    if which == "home":  # the people followed, and what the user posted here
        posts = [p for p in top if (p["author"] in follows and (p in FEED or p in made))
                 or (p["author"] == username and p in made)]
    elif which == "friends":  # the people who follow back: ada and grace, here
        posts = [p for p in top if p["author"] == "grace" and username == "ada"]
    else:
        posts = top
    posts = sorted(readable(posts, username), key=lambda p: p["id"], reverse=True)
    before = query.get("before_id", [None])[0]
    if before is not None:
        posts = [p for p in posts if p["id"] < int(before)]
    limit = min(int(query.get("limit", ["50"])[0]), 100)
    return page_of(posts[:limit], len(posts) > limit, username)


def png(width, height, pixel):
    """A PNG, stdlib only: pixel(x, y) -> (r, g, b)."""
    rows = b"".join(
        b"\x00" + bytes(c for x in range(width) for c in pixel(x, y)) for y in range(height)
    )

    def chunk(kind, data):
        return (struct.pack(">I", len(data)) + kind + data
                + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF))

    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def picture(path):
    """The picture for a media path a profile names, or None. Each is drawn so a person can tell
    them apart: a banner is a wide gradient, a card a dark one, an avatar a disc on a ground."""
    known = {DEFAULT_AVATAR} | {
        u[k] for u in list(USERS.values()) + list(AUTHORS.values())
        for k in ("avatar_url", "header_image_url", "card_image_url", "profile_bg_url") if u.get(k)
    } | {f for f, (mime, _) in FILES.items() if mime == "image/png"}
    if path not in known:
        return None
    if "header" in path:
        return png(300, 100, lambda x, y: (40 + x * 180 // 300, 90 + y, 160 - x * 60 // 300))
    if "card" in path:
        return png(240, 120, lambda x, y: (90 + x // 3, 50 + y, 150 - x // 4))
    if "/bg-" in path:  # a page background: soft diagonal bands
        return png(320, 180, lambda x, y: (30, 40 + ((x + y) // 20 % 2) * 20, 60))
    if "/library/" in path:  # a file of ada's own: 4:3, a band of a colour of its own
        tint = [(60, 120, 190), (190, 110, 60), (80, 160, 110), (150, 90, 170)][sum(path.encode()) % 4]
        return png(160, 120, lambda x, y: tint if 30 <= y < 90 else (235, 232, 222))
    if "/media/" in path:  # a post's picture: 4:3, stripes in a colour of its own
        tint = [(200, 90, 60), (60, 140, 200), (90, 170, 90), (180, 160, 60)][sum(path.encode()) % 4]
        return png(160, 120, lambda x, y: tint if (x // 16 + y // 16) % 2 else (230, 225, 210))
    seed = sum(path.encode()) % 3
    ground = [(70, 110, 200), (200, 120, 60), (90, 160, 90)][seed]
    return png(64, 64, lambda x, y: (240, 230, 210) if (x - 32) ** 2 + (y - 26) ** 2 < 196
               or (x - 32) ** 2 + (y - 70) ** 2 < 900 else ground)


class State:
    def __init__(self, log_path):
        self.lock = threading.Lock()
        self.live = {}  # token -> username
        self.log_path = log_path
        self.likes = set()  # (username, post id): a heart from that user
        self.dislikes = set()  # (username, post id): a thumbs-down; never with a heart
        self.read_level = {}  # username -> their content filter, where they set one
        self.call_policy = {}  # username -> their call rules (GET/PUT /calls/policy), once set
        self.blocks = {}  # username -> {blocked user id: when}, as POST /social/block/{id} made
        self.follows = {u: set(f) for u, f in FOLLOWS.items()}
        self.made = []  # posts made here, newest first
        self.deleted = set()
        self.next_id = 400
        self.viewed = set()  # notification ids marked viewed
        self.files = {}  # file id -> an uploaded file (upload_record)
        self.next_file = 900
        self.resumable = {}  # upload id -> a resumable upload under way
        # Direct messages: conversations by id, each with its plaintext and its sealed messages.
        self.convs = {}
        for c in CONVERSATIONS:
            self.convs[c["id"]] = {
                "id": c["id"], "a": c["a"], "b": c["b"], "encrypted": c["encrypted"],
                "created_at": c["created_at"],
                "plain": [{"id": 80000 + 10 * c["id"] + i, "sender": m[0], "at": m[1],
                           "content": m[2]} for i, m in enumerate(c["messages"])],
                "sealed": [dict(m, envelope=None, algorithm="dr-v1",
                                keys={"ada": {"wrapped_key": m["wrapped_key"], "header": m["header"]}}
                                if m["wrapped_key"] else {})
                           for m in (SEALED_ELSEWHERE if c["id"] == 901 else [])],
            }
        # calls (txwtf's C1, POST /stub/calls sets how they answer): call id -> the call
        self.calls = {}
        self.next_call = 1
        # relay_url: the stub's own GET /stub/relay once it listens (main), where a call stays
        # connecting
        self.call_cfg = {"enabled": True, "relay_url": "", "refuse": 0, "token_refuse": 0,
                         "answer_relay_url": "", "relay_drop": False, "accept_refuse": ""}
        self.ring_on_connect = None  # --ring: (username, conversation id)
        self.next_conv = 950
        self.next_dm = 90000
        self.tickets = {}  # a /ws/ticket's ticket -> its user, until redeemed
        self.sockets = []  # (username, queue of what to send) for each /ws/events socket
        self.traffic_paused = False  # /stub/traffic: traffic.live's pushes held
        self.next_notification = 600
        self.arrived = False  # whether ARRIVAL has come (on ivy's first GET of her conversations)
        self.keys = {}     # username -> the published identity, signed prekey, one-time prekeys
        self.backups = {}  # username -> the backup blob, as given
        self.next_user = 100  # the ids of accounts made here (POST /user/register)
        self.verify_sent = set()  # who asked for an email verification code
        self.verified = set()  # who sent it back
        self.guest_challenges = {}  # a /guest/challenge's challenge -> when it expires
        self.guests = {}  # a device key (base64url) -> its guest's username

    def log(self, entry):
        if not self.log_path:
            return
        with self.lock, open(self.log_path, "a", encoding="utf-8") as f:
            f.write(json.dumps(entry) + "\n")


# --- device-key guests: POST /guest/challenge and /guest/login, as TX.WTF 0.7.2 answers them -----
# A guest signs "txwtf-guest-v1\0" + the site's OIDC issuer + "\0" + a single-use challenge with an
# Ed25519 device key; the same key is always the same guest. The issuer is
# GET /.well-known/openid-configuration's; TX.WTF's is https://<its local domain>, https://localhost
# unless one is set, and /stub/issuer sets another for a test. Ed25519 (RFC 8032 section 5.1.7) is
# checked here in pure Python, verify only, so the stub stays on the standard library.
ISSUER = ["https://localhost"]
GUEST_SIGNED = b"txwtf-guest-v1\0"
# What a guest may call (TX.WTF's GUEST_ROUTES, the ones nicotina reaches); else a 403.
GUEST_ROUTES = (("GET", "/user/"), ("POST", "/user/logout"), ("POST", "/ws/ticket"),
                ("GET", "/social/dm/conversations"), ("POST", "/social/dm/conversations"))
GUEST_ROUTE_PREFIXES = ("/social/dm/conversations/", "/user/by-username/", "/calls")

_P = 2**255 - 19
_L = 2**252 + 27742317777372353535851937790883648493
_D = -121665 * pow(121666, _P - 2, _P) % _P
_I = pow(2, (_P - 1) // 4, _P)


def _ed_add(a, b):
    x1, y1, z1, t1 = a
    x2, y2, z2, t2 = b
    A, B = (y1 - x1) * (y2 - x2) % _P, (y1 + x1) * (y2 + x2) % _P
    C, D = t1 * 2 * _D * t2 % _P, z1 * 2 * z2 % _P
    E, F, G, H = B - A, D - C, D + C, B + A
    return (E * F % _P, G * H % _P, F * G % _P, E * H % _P)


def _ed_mul(s, pt):
    q = (0, 1, 1, 0)
    while s > 0:
        if s & 1:
            q = _ed_add(q, pt)
        pt, s = _ed_add(pt, pt), s >> 1
    return q


def _ed_x(y, sign):
    if y >= _P:
        return None
    x2 = (y * y - 1) * pow(_D * y * y + 1, _P - 2, _P) % _P
    if x2 == 0:
        return None if sign else 0
    x = pow(x2, (_P + 3) // 8, _P)
    if (x * x - x2) % _P:
        x = x * _I % _P
    if (x * x - x2) % _P:
        return None
    return _P - x if (x & 1) != sign else x


def _ed_point(s):
    y = int.from_bytes(s, "little")
    sign, y = y >> 255, y & ((1 << 255) - 1)
    x = _ed_x(y, sign)
    return None if x is None else (x, y, 1, x * y % _P)


_GY = 4 * pow(5, _P - 2, _P) % _P
_G = (_ed_x(_GY, 0), _GY, 1, _ed_x(_GY, 0) * _GY % _P)


def ed25519_verify(public, message, signature):
    """Whether signature is public's Ed25519 signature of message (RFC 8032 5.1.7)."""
    if len(public) != 32 or len(signature) != 64:
        return False
    a, r = _ed_point(public), _ed_point(signature[:32])
    s = int.from_bytes(signature[32:], "little")
    if a is None or r is None or s >= _L:
        return False
    h = int.from_bytes(hashlib.sha512(signature[:32] + public + message).digest(), "little") % _L
    left, right = _ed_mul(s, _G), _ed_add(r, _ed_mul(h, a))
    return ((left[0] * right[2] - right[0] * left[2]) % _P == 0
            and (left[1] * right[2] - right[1] * left[2]) % _P == 0)


def b64url_decode(s):
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def b64url(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def _ed_encode(pt):
    zi = pow(pt[2], _P - 2, _P)
    x, y = pt[0] * zi % _P, pt[1] * zi % _P
    return (y | ((x & 1) << 255)).to_bytes(32, "little")


def ed25519_keys(seed):
    """(the scalar, the prefix, the public key) of a 32-byte seed (RFC 8032 5.1.5)."""
    h = hashlib.sha512(seed).digest()
    a = int.from_bytes(h[:32], "little")
    a &= (1 << 254) - 8
    a |= 1 << 254
    return a, h[32:], _ed_encode(_ed_mul(a, _G))


def ed25519_sign(seed, message):
    """seed's Ed25519 signature of message (RFC 8032 5.1.6)."""
    a, prefix, public = ed25519_keys(seed)
    r = int.from_bytes(hashlib.sha512(prefix + message).digest(), "little") % _L
    big_r = _ed_encode(_ed_mul(r, _G))
    k = int.from_bytes(hashlib.sha512(big_r + public + message).digest(), "little") % _L
    return big_r + ((r + k * a) % _L).to_bytes(32, "little")


def guest_route(method, path):
    return (method, path) in GUEST_ROUTES or any(path.startswith(p) for p in GUEST_ROUTE_PREFIXES)


def email_verified(username):
    """An account's address verified: as its entry says (mary's isn't, nor one made here), or since
    the code came back (POST /email/verify)."""
    if LIVE is not None and username in LIVE.verified:
        return True
    return USERS.get(username, {}).get("email_verified", True)


def login_response(username):
    u = USERS[username]
    user = {  # User; the required fields and the ones the client might read
        "id": u["id"],
        "username": username,
        "email": u["email"],
        "password": "",
        "name": u["name"],
        "created_time": u["created_time"],
        "modified_time": u["created_time"],
        "accessed_time": "2026-10-30T11:59:00",
        "enabled": True,
        "email_verified": email_verified(username),
        "login_2fa_email_enabled": u["login_2fa_email_enabled"],
        "force_password_change": u["force_password_change"],
    }
    return {
        "user": user,
        "expires": "2026-10-30T13:00:00",
        "token": token_of(username),
        "session_uuid": "session-" + username,
        "force_password_change": u["force_password_change"],
    }


# txwtf's default avatar (the default_avatar setting), for an account with none of its own. Header
# and card images have no default: null means the theme's colour.
DEFAULT_AVATAR = "/static/img/atxcf_logo_small.jpg"
SITE_VERSION = "0.6.0"  # the txwtf version /social/site-info reports


def profile_response(username):
    u = USERS[username]
    body = {
        "id": u["id"],
        "username": username,
        "email": u["email"],
        "name": u["name"],
        "avatar_url": u.get("avatar_url", DEFAULT_AVATAR),
        "avatar_file_id": 11 if u.get("avatar_url") else None,
        "header_image_url": u.get("header_image_url"),
        "header_image_file_id": 12 if u.get("header_image_url") else None,
        "header_text": None,
        "card_image_url": u.get("card_image_url"),
        "card_image_file_id": 13 if u.get("card_image_url") else None,
        "profile_bg_url": u.get("profile_bg_url"),
        "profile_bg_file_id": 14 if u.get("profile_bg_url") else None,
        "email_verified": email_verified(username),
        "notification_email_enabled": True,
        "login_2fa_email_enabled": u["login_2fa_email_enabled"],
        "description": u["description"],
        "enabled": True,
        "created_time": u["created_time"],
        "last_login": "2026-10-30T11:59:00",
        "last_login_country": u.get("country", "US"),
        "timezone": "UTC",
        "timezone_source": "geoip",
        "view_count": u.get("view_count", 3),
        "post_count": u["post_count"],
        "status": u.get("status", "offline"),  # presence, raw: online, away, busy, ...
        "is_admin": u.get("is_admin", False),
        "is_guest": u.get("is_guest", False),
        "storage_limit": None,
        "emblems": u.get("emblems", []),  # the profile's key is emblem_type (a post author's: type)
        "groups": [
            {"group_id": i + 1, "group_name": g, "is_group_admin": False}
            for i, g in enumerate(u["groups"])
        ],
    }
    return ADMIN.patch_profile(username, body) if ADMIN else body


def names_by_id():
    return {v["id"]: n for n, v in list(USERS.items()) + list(AUTHORS.items())}


# The stub's call-signing key (a fixed seed: these are tests) and its key set (GET /calls/keys),
# a JWK Set as txwtf/core/call_tokens.py publishes it.
CALL_SEED = hashlib.sha256(b"nicotina stub call key").digest()
CALL_KID = "stub-call-1"
CALL_KEYS = {"keys": [{"kty": "OKP", "crv": "Ed25519", "x": b64url(ed25519_keys(CALL_SEED)[2]),
                       "kid": CALL_KID, "use": "sig", "alg": "EdDSA"}]}


def call_token(call_id, subject, name, guest, device_key, media, audience):
    """A call token as txwtf/core/call_tokens.py mints one: an EdDSA JWT, typ cvc-call+jwt, its
    claims in its order. The issuer is the stub's (ISSUER), as discovery names it."""
    now = int(time.time())
    header = {"alg": "EdDSA", "kid": CALL_KID, "typ": "cvc-call+jwt"}
    claims = {"iss": ISSUER[0], "aud": audience, "call": call_id, "sub": str(subject),
              "name": name, "guest": bool(guest), "dk": device_key, "max": 8, "media": media,
              "iat": now, "exp": now + 120, "jti": b64url(secrets.token_bytes(16))}
    signing = (b64url(json.dumps(header, separators=(",", ":")).encode()) + "." +
               b64url(json.dumps(claims, separators=(",", ":")).encode()))
    return signing + "." + b64url(ed25519_sign(CALL_SEED, signing.encode()))


# A call's own routes after its id: POST /calls/{id}/accept, /decline, /leave, /token.
CALL_ACT = re.compile(r"/calls/([^/]+)/(accept|decline|leave|token)")


def call_brief(name):
    """A member as core/calls.py's _brief names them: {id, name, username, guest}."""
    u = USERS.get(name) or AUTHORS.get(name) or {}
    return {"id": u.get("id"), "name": u.get("name"), "username": name,
            "guest": bool(u.get("is_guest"))}


def conv_member(c, user):
    """Whether user is in conversation c: its two people, or a group's members."""
    return user in (c.get("members") or (c["a"], c["b"]))


def names_to_id(username):
    return (USERS.get(username) or AUTHORS[username])["id"]


def tx_event(event_type, category, channel, user_id, data, metadata=None):
    """An event as txwtf's /ws/events sends it: TxEvent.to_dict() (txwtf/core/events.py), which
    has event_type and no "type" key."""
    return {"event_id": uuid.uuid4().hex, "event_type": event_type, "category": category,
            "timestamp": time.strftime("%Y-%m-%dT%H:%M:%S+00:00", time.gmtime()), "data": data,
            "user_id": user_id, "target_user_ids": [user_id], "channel": channel,
            "permissions_required": [], "metadata": metadata or {}}


CALL_POLICY_DEFAULT = {"from": "everyone", "anonymous": "allow", "countries_mode": "off",
                       "countries": [], "in_call": "mutuals", "dms": {"guests": "allow"}}
CALL_POLICY_CHOICES = {"from": ("everyone", "accounts", "contacts"), "anonymous": ("allow", "block"),
                       "countries_mode": ("off", "deny", "allow"), "in_call": ("mutuals", "busy")}


def call_policy_apply(policy, changes):
    """txwtf/core/call_policy.py's _apply: each field named, checked; the error's text, or None.
    Countries: two letters, as assigned ones are here (ZZ and XX aren't)."""
    if not isinstance(changes, dict):
        return "a JSON object"
    new = json.loads(json.dumps(policy))
    for name, choices in CALL_POLICY_CHOICES.items():
        if name in changes:
            if changes[name] not in choices:
                return "{} must be one of: {}".format(name, ", ".join(choices))
            new[name] = changes[name]
    if "countries" in changes:
        raw = changes["countries"] or []
        if not isinstance(raw, list):
            return "countries must be a list"
        codes = set()
        for c in raw:
            code = str(c).strip().upper()
            if not re.fullmatch(r"[A-Z]{2}", code) or code in ("ZZ", "XX"):
                return "not an assigned ISO 3166-1 country code: {!r}".format(c)
            codes.add(code)
        if len(codes) > 250:
            return "at most 250 countries"
        new["countries"] = sorted(codes)
    dms = changes.get("dms")
    if dms is not None:
        if not isinstance(dms, dict):
            return "dms must be an object"
        if "guests" in dms:
            if dms["guests"] not in ("allow", "block"):
                return "dms.guests must be one of: allow, block"
            new["dms"] = {"guests": dms["guests"]}
    policy.clear()
    policy.update(new)
    return None


def user_by_id(user_id):
    """The username of an account or an author here with this id, or None."""
    for n, u in USERS.items():
        if u["id"] == user_id:
            return n
    for n, a in AUTHORS.items():
        if a["id"] == user_id:
            return n
    return None


def public_profile(user_id):
    """GET /user/profile/{id}: an account's profile, or an author's who has no account here."""
    for n, u in USERS.items():
        if u["id"] == user_id:
            return profile_response(n)
    for n, a in AUTHORS.items():
        if a["id"] == user_id:
            body = {"id": a["id"], "username": n, "name": a["name"],
                    "avatar_url": a.get("avatar_url", DEFAULT_AVATAR), "header_image_url": None,
                    "card_image_url": None, "profile_bg_url": None, "description": None,
                    "created_time": "2025-01-01T00:00:00", "last_login_country": a.get("country"),
                    "view_count": 10, "post_count": sum(1 for p in all_posts() if p["author"] == n),
                    "status": a.get("status", "offline"), "is_admin": False, "emblems": [],
                    "groups": [], "enabled": True}
            return ADMIN.patch_profile(n, body) if ADMIN else body
    return None


# Uploads: at most this big (txwtf's storage max_file_size is configurable; this keeps the
# stub's memory bounded), and the chunk size the resumable upload advertises, as txwtf's.
MAX_UPLOAD = 64 * 1024 * 1024
RESUMABLE_CHUNK = 8 * 1024 * 1024


def upload_record(user, name, mime, data, state):
    """Keep an uploaded file (state.lock held); its FileUploadResponse."""
    fid = state.next_file
    state.next_file += 1
    url = "/uploads/attached/%d/%s" % (fid, name)
    state.files[fid] = {"user": user, "name": name, "mime": mime, "data": bytes(data), "url": url}
    return {"id": fid, "original_name": name, "mime_type": mime, "file_size": len(data),
            "url": url, "downsampled": False, "original_size": None, "is_encrypted": False,
            "content_url": "/social/files/%d/content" % fid, "owner_id": USERS[user]["id"],
            "is_private": False}


def multipart_file(content_type, body, field):
    """The part named `field` of a multipart/form-data body: (filename, mime, bytes), or None."""
    _, _, boundary = content_type.partition("boundary=")
    boundary = boundary.strip().strip('"')
    if not boundary:
        return None
    for part in body.split(b"--" + boundary.encode()):
        head, sep, content = part.partition(b"\r\n\r\n")
        if not sep:
            continue
        headers = head.decode("utf-8", "replace")
        if 'name="%s"' % field not in headers or "filename=" not in headers:
            continue
        filename = headers.split('filename="', 1)[1].split('"', 1)[0]
        mime = "application/octet-stream"
        for line in headers.split("\r\n"):
            if line.lower().startswith("content-type:"):
                mime = line.split(":", 1)[1].strip()
        if content.endswith(b"\r\n"):
            content = content[:-2]
        return filename.replace("%22", '"'), mime, content
    return None


def make_handler(state):
    class Handler(BaseHTTPRequestHandler):
        server_version = "stub-txwtf/1"

        def log_message(self, fmt, *args):  # quiet: the JSON log is the record
            pass

        def reply(self, status, body, headers=None):
            data = json.dumps(body).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            for key, value in (headers or {}).items():
                self.send_header(key, value)
            self.end_headers()
            self.wfile.write(data)
            return status

        def bearer_user(self):
            """(username, None), or (None, the detail to refuse with)."""
            auth = self.headers.get("Authorization")
            scheme, _, token = (auth or "").partition(" ")
            if scheme != "Bearer" or not token:
                return None, "Not authenticated"
            with state.lock:
                user = state.live.get(token)
            if user and ADMIN and ADMIN.disabled(user):  # an admin disabled the account
                return None, f"Disabled user {user}({names_to_id(user)}) (DisabledUser)"
            return (user, None) if user else (None, "Invalid token (InvalidTokenSignature)")

        def profile_of(self, username):
            """GET /user/profile/{id}'s answer for an account (stub_admin's routes reply with it)."""
            return public_profile(names_to_id(username))

        def json_body(self):
            n = int(self.headers.get("Content-Length") or 0)
            raw = self.rfile.read(n) if n else b""
            try:
                body = json.loads(raw or b"{}")
            except ValueError:
                return None
            return body if isinstance(body, dict) else None

        def raw_body(self):
            n = int(self.headers.get("Content-Length") or 0)
            return self.rfile.read(n) if n else b""

        def uploaded(self, record):
            """The log's line for a file uploaded whole: its name, size and sha256."""
            state.log({"upload": record["name"], "size": len(record["data"]),
                       "sha256": hashlib.sha256(record["data"]).hexdigest()})

        def reply_bytes(self, status, data, content_type):
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(data)))
            # as txwtf's /uploads mount: never shown inline by a browser
            self.send_header("Content-Disposition", "attachment")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            self.wfile.write(data)
            return status

        def media_file(self, name):
            """--media-feed's pictures, as Starlette's StaticFiles answers: an ETag and a
            Last-Modified, a 304 to a request that has them, and no Cache-Control."""
            fpath = os.path.join(MEDIA_FEED, os.path.basename(unquote(name)))
            try:
                st = os.stat(fpath)
            except OSError:
                return self.reply(404, {"detail": "Not Found"})
            etag = '"%x-%x"' % (int(st.st_mtime), st.st_size)
            modified = datetime.datetime.fromtimestamp(st.st_mtime, datetime.timezone.utc).strftime(
                "%a, %d %b %Y %H:%M:%S GMT")
            if self.headers.get("If-None-Match") == etag:
                self.send_response(304)
                self.send_header("ETag", etag)
                self.send_header("Content-Length", "0")
                self.end_headers()
                return 304
            with open(fpath, "rb") as f:
                data = f.read()
            self.send_response(200)
            self.send_header("Content-Type", "image/png" if name.endswith(".png") else "image/jpeg")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("ETag", etag)
            self.send_header("Last-Modified", modified)
            self.send_header("Content-Disposition", "attachment")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            self.wfile.write(data)
            return 200

        def handle_one(self, method):
            with state.lock:
                post_from_file()
            path, _, query = self.path.partition("?")
            query = parse_qs(query)
            # The instance may sit below a path: start at the first known top-level segment.
            starts = [i for i in (path.find(p) for p in TOP_LEVEL) if i >= 0]
            if starts:
                path = path[min(starts):]
            if method == "POST" and path == "/user/login":
                return self.login(), None
            if method == "GET" and APPS and self.path.startswith("/apps/"):
                # --apps: an application's pack or a page, public, as a site serves a download
                name = unquote(self.path[len("/apps/"):].partition("?")[0])
                full = os.path.join(APPS, name)
                if ("/" in name or "\\" in name or name.startswith(".")
                        or not os.path.isfile(full)):
                    return self.reply(404, {"detail": "Not Found"}), None
                with open(full, "rb") as f:
                    data = f.read()
                mime = ("application/vnd.cvc.aria+zip" if name.endswith(".aria")
                        else "text/html; charset=utf-8" if name.endswith(".html")
                        else "application/octet-stream")
                return self.reply_bytes(200, data, mime), None
            if method == "GET" and WEB and (self.path == "/web" or self.path.startswith("/web/")):
                # --web: a page and its files, at the site's origin
                rel = unquote(self.path[len("/web"):].partition("?")[0]).lstrip("/") or "index.html"
                full = os.path.realpath(os.path.join(WEB, rel))
                if os.path.isdir(full):
                    full = os.path.join(full, "index.html")
                if not full.startswith(WEB + os.sep) or not os.path.isfile(full):
                    return self.reply(404, {"detail": "Not Found"}), None
                with open(full, "rb") as f:
                    data = f.read()
                self.send_response(200)
                self.send_header("Content-Type", WEB_TYPES.get(os.path.splitext(full)[1],
                                                               "application/octet-stream"))
                self.send_header("Content-Length", str(len(data)))
                self.send_header("Cache-Control", "no-store")
                if WEB_CSP:
                    self.send_header("Content-Security-Policy", WEB_CSP)
                self.end_headers()
                self.wfile.write(data)
                return 200, None
            # device-key guests (above): public, as TX.WTF's are
            if method == "GET" and path == "/.well-known/openid-configuration":
                return self.reply(200, {"issuer": ISSUER[0]}), None
            if method == "POST" and path == "/stub/issuer":
                ISSUER[0] = self.json_body().get("issuer", "https://localhost")
                return self.reply(200, {"issuer": ISSUER[0]}), None
            if method == "POST" and path == "/guest/challenge":
                challenge = secrets.token_urlsafe(32)
                with state.lock:
                    state.guest_challenges[challenge] = time.time() + 60
                return self.reply(200, {"challenge": challenge, "expires_in": 60}), None
            if method == "POST" and path == "/guest/login":
                return self.guest_login(), None
            if method == "POST" and path == "/stub/push":
                return self.push(self.json_body() or {}), None
            if method == "POST" and path == "/stub/event":
                return self.push_event(self.json_body() or {}), None
            if method == "GET" and path == "/stats/public":
                # public, as txwtf's (no login; Cache-Control says how long it holds); the log
                # names who asked, when a session came with it
                user = self.bearer_user()[0]
                if PUBLIC_CONFIG["refuse"]:  # txwtf/api/country_policy.py's refusal_response
                    country = PUBLIC_CONFIG["refuse"]
                    return self.reply(403, {
                        "detail": "This server does not accept connections from your country "
                                  f"({country}).",
                        "error": "CountryRefused", "country": country},
                        {"Cache-Control": "no-store"}), user
                if not PUBLIC_CONFIG["enabled"]:
                    return self.reply(404, {"detail": "Public stats are turned off"}), user
                data = json.dumps(public_stats()).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(data)))
                self.send_header("Cache-Control", "public, max-age=60")
                self.end_headers()
                self.wfile.write(data)
                return 200, user
            if method == "POST" and path == "/stub/public-stats":
                body = self.json_body() or {}
                PUBLIC_CONFIG["enabled"] = bool(body.get("enabled", True))
                PUBLIC_CONFIG["hidden_sections"] = [
                    s for s in body.get("hidden_sections") or [] if s in PUBLIC_SECTIONS]
                PUBLIC_CONFIG["refuse"] = str(body.get("refuse") or "")
                return self.reply(200, dict(PUBLIC_CONFIG)), None
            if method == "POST" and path == "/stub/traffic":
                body = self.json_body() or {}
                with state.lock:
                    if "pause" in body:
                        state.traffic_paused = bool(body["pause"])
                    if "deny" in body and ADMIN:
                        ADMIN.traffic_denied = {body["deny"]} if body["deny"] else set()
                    if "fail_series" in body and ADMIN:
                        ADMIN.traffic_fail = int(body["fail_series"])
                    if body.get("push"):
                        for _, q, *_ in state.sockets:
                            q.put("traffic")
                state.log({"stub_traffic": body})
                return self.reply(200, {"paused": state.traffic_paused}), None
            if method == "POST" and path == "/stub/drop":
                with state.lock:
                    for _, q, *_ in state.sockets:
                        q.put(None)
                return self.reply(200, {"dropped": len(state.sockets)}), None
            if method == "POST" and path == "/user/login/2fa":
                return self.login_2fa(), None
            if (method == "GET" and path.startswith("/social/emojis/")
                    and path.endswith("/image")):
                # an image-backed custom emoji, public as txwtf's (a gear: a ring on a square)
                if path != "/social/emojis/12/image":
                    return self.reply(404, {"detail": "Not Found"}), None
                gear = png(32, 32, lambda x, y: (120, 120, 130) if 64 <= (x - 16) ** 2 + (y - 16) ** 2
                           <= 196 else (250, 200, 60))
                return self.reply_bytes(200, gear, "image/png"), None
            if method == "GET" and path == "/social/site-info":
                # what the sign-in form shows of a site, public as txwtf's: its title, tagline
                # (description), version and logo (a path on the instance, as txwtf's default)
                site = ADMIN.site if ADMIN else {}
                return self.reply(200, {
                    "title": site.get("title", ""), "description": site.get("description", ""),
                    "version": SITE_VERSION, "logo": DEFAULT_AVATAR,
                    "logo_small": DEFAULT_AVATAR, "logo_file_id": None,
                    "logo_small_file_id": None, "logo_file_url": None,
                    "logo_small_file_url": None, "login_hero_file_id": None,
                    "login_hero_file_url": None, "login_hero_url": None,
                    "default_theme": None}), None
            if method == "GET" and path.startswith("/site/"):
                # the site's settings, public as txwtf's: the client's window is titled by
                # /site/title; the Admin view's Site section shows the rest
                value = ADMIN.site_value(path[len("/site/"):]) if ADMIN else None
                if value is None:
                    return self.reply(404, {"detail": "Not Found"}), None
                return self.reply(200, value), None
            if (method == "GET" and path.startswith("/social/files/")
                    and path.endswith("/content")):
                # a file's bytes by id, as txwtf's get_file_content: auth optional, and a private
                # file (every one of LIBRARY's) to its owner only, else 404
                user = self.bearer_user()[0]
                fid = path[len("/social/files/"):-len("/content")]
                f = next((f for f in LIBRARY if str(f["id"]) == fid), None)
                if not f or f["owner"] != user:
                    return self.reply(404, {"detail": "File not found"}), user
                mime, source = FILES[f["url"]]
                if isinstance(source, str):
                    with open(os.path.join(FIXTURES, source), "rb") as fh:
                        data = fh.read()
                else:
                    data = picture(f["url"])
                return self.reply_bytes(200, data, mime), user
            if method == "GET" and MEDIA_FEED and path.startswith("/uploads/feed/"):
                return self.media_file(path[len("/uploads/feed/"):]), None
            if method == "GET" and (path.startswith("/uploads/") or path.startswith("/static/")):
                # no auth, as txwtf serves them
                with state.lock:
                    up = next((f for f in state.files.values() if f["url"] == path), None)
                if up:
                    return self.reply_bytes(200, up["data"], up["mime"]), None
                mime, source = FILES.get(path, ("image/png", None))
                if isinstance(source, str):  # a recording in tests/fixtures
                    with open(os.path.join(FIXTURES, source), "rb") as f:
                        data = f.read()
                else:
                    data = source if source is not None else picture(path)
                if data is None:
                    return self.reply(404, {"detail": "Not Found"}), None
                return self.reply_bytes(200, data, mime), None
            # A new account, and what its form asks first: public, as txwtf's
            if method == "POST" and path == "/user/register":
                return self.register(), None
            if method == "GET" and path == "/invite/mode":
                return self.reply(200, {"invite_only": bool(ADMIN and ADMIN.invite_only)}), None
            if method == "GET" and path.startswith("/invite/validate/"):
                ok, why = ADMIN.invite_check(unquote(path.rsplit("/", 1)[1])) if ADMIN else (False, "no codes")
                return self.reply(200, {"valid": ok, "error": None if ok else why}), None
            if method == "GET" and MAIL:  # a mail attachment by its signed URL: no auth
                done = MAIL.attachment(self, path)
                if done is not None:
                    return done, None
            if method == "GET" and path == "/calls/config":  # txwtf/api/calls.py: no login
                cfg = state.call_cfg
                return self.reply(200, {"enabled": bool(cfg["enabled"]), "allow_anonymous": True,
                                        "relay_url": cfg["relay_url"] if cfg["enabled"] else None,
                                        "max_members": 8}), None
            if method == "GET" and path == "/calls/keys":  # the call key set, a JWK Set
                return self.reply(200, CALL_KEYS), None
            if method == "POST" and path == "/stub/calls":  # (tests only) how calls answer
                body = self.json_body() or {}
                with state.lock:
                    for k in ("enabled", "relay_url", "refuse", "token_refuse", "answer_relay_url",
                              "relay_drop", "accept_refuse"):
                        if k in body:
                            state.call_cfg[k] = body[k]
                state.log({"stub_calls": body})
                return self.reply(200, dict(state.call_cfg)), None
            if method == "POST" and path == "/stub/call":  # (tests only) another member's doing
                body = self.json_body() or {}
                out = self.stub_call(body)
                state.log({"stub_call": body.get("do"), "call": body.get("call"), "status": out[0]})
                return self.call_logged(out), None
            if method == "POST" and path == "/stub/group":  # (tests only) a group conversation
                body = self.json_body() or {}
                with state.lock:
                    cid = state.next_conv
                    state.next_conv += 1
                    state.convs[cid] = {"id": cid, "a": body.get("owner", "ada"), "b": None,
                                        "group": True, "name": body.get("name", "Engines"),
                                        "members": body.get("members", ["ada", "grace", "mary"]),
                                        "encrypted": False, "created_at": "2026-12-01T09:00:00",
                                        "plain": [], "sealed": []}
                return self.reply(200, {"id": cid}), None
            user, refused = self.bearer_user()
            if refused:
                return self.reply(401, {"detail": refused}), None
            if USERS.get(user, {}).get("is_guest") and not guest_route(method, path):
                return self.reply(403, {"detail": "Guests can't use this; sign in to an account "
                                                  "(GuestNotAllowed)"}), user
            if ADMIN:
                done = ADMIN.handle(self, method, unquote(path), query, user)
                if done:
                    return done[0], user
            # the call routes alone (it reads the body: /calls/policy is the Calls tab's, below)
            if (method == "POST" and path == "/calls") or CALL_ACT.fullmatch(path):
                done = self.calls_route(method, path, user)
                if done is not None:
                    return done, user
            if method == "GET" and path == "/user/":
                time.sleep(USERS[user].get("profile_delay", 0))  # a slow instance, for the spinner
                return self.reply(200, profile_response(user)), user
            if method == "GET" and path == "/billing/scrip/balance":
                u = USERS[user]
                return (
                    self.reply(
                        200,
                        {
                            "symbol": "SCRIP",
                            "balance": u["balance"],
                            "runway_days": u["runway_days"],
                            "cents_equivalent": u["cents"],
                        },
                    ),
                    user,
                )
            if method == "GET" and path in ("/social/timeline/home", "/social/timeline/public"):
                return self.reply(200, feed(user, path.rsplit("/", 1)[1], query)), user
            if method == "GET" and path == "/social/timeline/friends":
                return self.reply(200, feed(user, "friends", query)), user
            if method == "GET" and path.startswith("/social/timeline/tag/"):
                return self.reply(200, tag_feed(path.rsplit("/", 1)[1], query, user)), user
            if method == "GET" and path == "/social/tags":
                return self.reply(200, tag_list(query)), user
            if method == "GET" and path == "/search/search":
                return self.reply(200, search(query.get("q", [""])[0], user,
                                              query.get("categories", [""])[0])), user
            if method == "GET" and path.startswith("/user/by-username/"):
                # who a mention names (txwtf's get_user_by_username: id, username, name, avatar)
                name = path.rsplit("/", 1)[1]
                u = USERS.get(name) or AUTHORS.get(name)
                if u is None:
                    return self.reply(404, {"detail": "User not found"}), user
                return self.reply(200, {"id": u["id"], "username": name, "name": u["name"],
                                        "avatar_url": u.get("avatar_url", DEFAULT_AVATAR)}), user
            if method == "GET" and path.startswith("/user/profile/"):
                tail = path.rsplit("/", 1)[1]
                found = public_profile(int(tail)) if tail.isdigit() else None
                if found is None:
                    return self.reply(404, {"detail": "User not found"}), user
                return self.reply(200, found), user
            if method == "GET" and path.startswith("/social/follow/check/"):
                uid = int(path.rsplit("/", 1)[1])
                with state.lock:
                    following = names_by_id().get(uid) in state.follows.get(user, set())
                return self.reply(200, {"is_following": following, "user_id": uid}), user
            if method == "POST" and path == "/social/follow":
                uid = (self.json_body() or {}).get("user_id")
                if uid not in names_by_id():
                    return self.reply(404, {"detail": "User not found"}), user
                with state.lock:
                    state.follows.setdefault(user, set()).add(names_by_id()[uid])
                return self.reply(200, {"message": "Followed", "following": True}), user
            if method == "DELETE" and path.startswith("/social/follow/"):
                uid = int(path.rsplit("/", 1)[1])
                with state.lock:
                    state.follows.setdefault(user, set()).discard(names_by_id().get(uid))
                return self.reply(200, {"message": "Unfollowed", "following": False}), user
            if method == "POST" and path == "/ws/ticket" and NO_LIVE:
                return self.reply(404, {"detail": "Not Found"}), user
            if method == "POST" and path == "/ws/ticket":
                ticket = "wst_" + secrets.token_hex(16)
                with state.lock:
                    state.tickets[ticket] = user
                return self.reply(200, {"ticket": ticket, "expires_in": 30}), user
            if method == "GET" and path == "/notifications/count":
                with state.lock:
                    n = sum(1 for x in NOTIFICATIONS
                            if not x["viewed"] and x["id"] not in state.viewed)
                return self.reply(200, {"unviewed_count": n if user == "ada" else 0}), user
            if method == "GET" and path.rstrip("/") == "/notifications":
                with state.lock:
                    items = [dict(x, user_id=1, viewed=x["viewed"] or x["id"] in state.viewed,
                                  extra_data=None, viewed_at=None, stale=False, gone_reason=None)
                             for x in NOTIFICATIONS] if user == "ada" else []
                return self.reply(200, {"notifications": items, "total_count": len(items),
                                        "unviewed_count": sum(1 for x in items if not x["viewed"]),
                                        "limit": 20, "offset": 0}), user
            if method == "POST" and path == "/notifications/viewed":
                with state.lock:
                    state.viewed |= {x["id"] for x in NOTIFICATIONS}
                return self.reply(200, {"message": "Marked viewed", "code": 0, "data": None}), user
            m = re.fullmatch(r"/notifications/(\d+)/viewed", path)
            if method == "POST" and m:
                nid = int(m.group(1))
                if user != "ada" or nid not in {x["id"] for x in NOTIFICATIONS}:
                    return self.reply(404, {"detail": "Notification not found"}), user
                with state.lock:
                    state.viewed.add(nid)
                return self.reply(200, {"message": "Marked viewed", "code": 0, "data": None}), user
            if method == "GET" and path == "/social/emojis":
                # the custom emoji to use (txwtf's list_emojis): :gear:, image-backed
                return self.reply(200, {"emojis": [
                    {"id": 12, "name": "gear", "shortcode": "gear", "url": "/social/emojis/12/image",
                     "unicode": None, "description": "A gear", "custom": True, "enabled": True,
                     "owner_user_id": 1, "owner_group_id": None,
                     "created_at": "2026-10-01T10:00:00"}],
                    "total": 1, "limit": 50, "offset": 0}), user
            if path == "/calls/policy" and method in ("GET", "PUT"):
                # txwtf/api/call_policy.py: the user's own call and DM rules; a bad value 400
                with state.lock:
                    policy = state.call_policy.setdefault(
                        user, json.loads(json.dumps(CALL_POLICY_DEFAULT)))
                    if method == "PUT":
                        why = call_policy_apply(policy, self.json_body())
                        if why:
                            return self.reply(400, {"detail": why}), user
                    view = json.loads(json.dumps(policy))
                return self.reply(200, view), user
            if method == "GET" and path == "/social/blocks":
                # txwtf's get_blocked_users: those the user blocked, newest first
                with state.lock:
                    mine = sorted(state.blocks.get(user, {}).items(), key=lambda kv: kv[1],
                                  reverse=True)
                rows = []
                for bid, when in mine:
                    name = user_by_id(bid) or f"user{bid}"
                    who = USERS.get(name) or AUTHORS.get(name) or {}
                    rows.append({"id": len(rows) + 1, "blocked_id": bid, "blocked_username": name,
                                 "blocked_name": who.get("name"),
                                 "blocked_avatar_url": who.get("avatar_url"), "reason": None,
                                 "created_at": when})
                return self.reply(200, {"blocked_users": rows, "limit": 50, "offset": 0}), user
            m = re.fullmatch(r"/social/block/check/(\d+)", path)
            if m and method == "GET":
                with state.lock:
                    blocked = int(m.group(1)) in state.blocks.get(user, {})
                return self.reply(200, {"is_blocked": blocked}), user
            m = re.fullmatch(r"/social/block/(\d+)", path)
            if m and method in ("POST", "DELETE"):
                bid = int(m.group(1))
                name = user_by_id(bid)
                if name is None:
                    return self.reply(404, {"detail": "User not found (UserNotFound)"}), user
                if name == user:
                    return self.reply(400, {"detail": "Cannot block yourself (InvalidInput)"}), user
                with state.lock:
                    mine = state.blocks.setdefault(user, {})
                    was = bid in mine
                    if method == "POST":
                        mine.setdefault(bid, time.strftime("%Y-%m-%dT%H:%M:%S"))
                    else:
                        mine.pop(bid, None)
                if method == "POST":
                    return self.reply(200, {"status": "blocked", "blocked_id": bid,
                                            "blocked_username": name,
                                            "already_blocked": was}), user
                return self.reply(200, {"status": "unblocked" if was else "not_blocked",
                                        "unblocked": was, "was_blocked": was}), user
            if path == "/social/settings/read-level" and method in ("GET", "PUT"):
                if method == "PUT":
                    body = self.json_body()
                    v = body.get("read_level") if isinstance(body, dict) else None
                    if not isinstance(v, int) or isinstance(v, bool):
                        return self.reply(422, {"detail": "read_level: an integer"}), user
                    with state.lock:
                        state.read_level[user] = max(-100, min(100, v))
                    return self.reply(200, {"read_level": read_level(user)}), user
                return self.reply(200, {"read_level": read_level(user), "min": -100, "max": 100,
                                        "default": DEFAULT_READ_LEVEL}), user
            if method == "POST" and path == "/social/posts":
                return self.create_post(user), user
            if method == "GET" and path == "/social/files/search":
                return self.reply(200, search_files(user, query)), user
            if path == "/social/files" or path.startswith("/social/files/resumable"):
                return self.files(method, path, user), user
            parts = path.split("/")  # ['', 'social', 'posts', ID, ...]
            if path.startswith("/social/posts/") and len(parts) >= 4 and parts[3].isdigit():
                pid = int(parts[3])
                target = next((p for p in all_posts() if p["id"] == pid), None)
                if target is None:
                    return self.reply(404, {"detail": "Post not found"}), user
                rest = "/".join(parts[4:])
                if method == "GET" and rest == "replies":
                    return self.reply(200, replies_of(pid, query, user)), user
                if method == "POST" and rest == "reactions":
                    with state.lock:
                        state.likes.add((user, pid))
                        state.dislikes.discard((user, pid))
                    return self.reply(200, {"message": "Reaction added", "emoji": "heart"}), user
                if method == "DELETE" and rest == "reactions":
                    with state.lock:
                        state.likes.discard((user, pid))
                    return self.reply(200, {"message": "Reaction removed"}), user
                if method in ("POST", "DELETE") and rest == "dislike":
                    with state.lock:
                        if method == "POST":
                            state.dislikes.add((user, pid))
                            state.likes.discard((user, pid))
                        else:
                            state.dislikes.discard((user, pid))
                    return self.reply(200, {"message": "Post disliked" if method == "POST"
                                            else "Dislike removed", "post_id": pid,
                                            "disliked": method == "POST"}), user
                if method == "DELETE" and rest == "":
                    if target["author"] != user and not (ADMIN and ADMIN.is_admin(user)):
                        return self.reply(403, {"detail": "Access denied to post %d "
                                                          "(PostAccessDenied)" % pid}), user
                    with state.lock:
                        state.deleted.add(pid)
                    return self.reply(200, {"message": "Post deleted"}), user
            if method == "GET" and path.startswith("/social/posts/"):
                found = [p for p in all_posts() if str(p["id"]) == path.rsplit("/", 1)[1]]
                if not found:
                    return self.reply(404, {"detail": "Post not found"}), user
                body = post_response(found[0], user)
                # GET /social/posts/{id} fills in the reactions the timeline leaves out
                body["reactions_summary"] = REACTIONS.get(found[0]["id"], [])
                return self.reply(200, body), user
            if method == "GET" and path.startswith("/social/timeline/user/"):
                try:
                    user_id = int(path.rsplit("/", 1)[1])
                except ValueError:
                    return self.reply(422, {"detail": "user_id must be an integer"}), user
                return self.reply(200, user_timeline(user_id, query, user)), user
            if method == "POST" and path == "/user/logout":
                token = self.headers["Authorization"].partition(" ")[2]
                with state.lock:
                    state.live.pop(token, None)
                return (
                    self.reply(200, {"message": "Successfully logged out", "code": 1, "data": None}),
                    user,
                )
            if path.startswith("/social/dm/") or path.startswith("/e2ee/"):
                return self.direct(method, path, query, user), user
            if method == "POST" and path == "/email/verify/send":
                # the code, "emailed": the log has it (an account's own address only)
                with state.lock:
                    state.verify_sent.add(user)
                state.log({"email_verify_sent": user, "to": USERS[user]["email"]})
                return self.reply(200, {"success": True, "message": "Verification email sent. "
                                        "Check your inbox for the code."}), user
            if method == "POST" and path == "/email/verify":
                code = str((self.json_body() or {}).get("code", ""))
                with state.lock:
                    sent = user in state.verify_sent
                if not sent or code != VERIFY_CODE:
                    return self.reply(400, {"detail": "Invalid verification code (InvalidInput)"}), user
                with state.lock:
                    state.verified.add(user)
                state.log({"email_verified": user})
                return self.reply(200, {"success": True, "message": "Email verified successfully!"}), user
            if path.startswith("/mail/") and MAIL:
                return MAIL.handle(self, method, path, query, user), user
            return self.reply(404, {"detail": "Not Found"}), user

        def files(self, method, path, user):
            """POST /social/files, and the resumable upload's endpoints (txwtf's social.py)."""
            if method == "POST" and path == "/social/files":
                body = self.raw_body()
                if len(body) > MAX_UPLOAD + 65536:
                    return self.reply(413, {"detail": "File too large. Max size: %d bytes" % MAX_UPLOAD})
                got = multipart_file(self.headers.get("Content-Type", ""), body, "file")
                if got is None:
                    return self.reply(422, {"detail": [{"loc": ["body", "file"],
                                                        "msg": "Field required", "type": "missing"}]})
                name, mime, data = got
                with state.lock:
                    made = upload_record(user, name, mime, data, state)
                    record = state.files[made["id"]]
                self.uploaded(record)
                return self.reply(200, made)
            if method == "POST" and path == "/social/files/resumable":
                body = self.json_body() or {}
                total = body.get("total_size")
                if not isinstance(total, int) or total <= 0:
                    return self.reply(400, {"detail": "total_size must be positive"})
                if total > MAX_UPLOAD:
                    return self.reply(413, {"detail": "File too large. Max size: %d bytes" % MAX_UPLOAD})
                upload_id = str(uuid.uuid4())
                with state.lock:
                    state.resumable[upload_id] = {
                        "user": user, "name": body.get("filename") or "upload",
                        "mime": body.get("mime_type") or "application/octet-stream",
                        "total": total, "data": bytearray()}
                return self.reply(200, {"upload_id": upload_id, "offset": 0,
                                        "chunk_size": RESUMABLE_CHUNK, "total_size": total})
            parts = path.split("/")  # ['', 'social', 'files', 'resumable', ID, ...]
            upload_id = parts[4] if len(parts) > 4 else ""
            with state.lock:
                up = state.resumable.get(upload_id)
            if up is None or up["user"] != user:
                self.raw_body()
                return self.reply(404, {"detail": "Upload session not found"})
            rest = "/".join(parts[5:])
            if method == "GET" and rest == "":
                return self.reply(200, {"upload_id": upload_id, "offset": len(up["data"]),
                                        "total_size": up["total"]})
            if method == "PATCH" and rest == "":
                chunk = self.raw_body()
                with state.lock:
                    have = len(up["data"])
                    if self.headers.get("Upload-Offset") != str(have):
                        mismatch = True
                    else:
                        mismatch = False
                        if not chunk:
                            return self.reply(400, {"detail": "Empty chunk"})
                        if have + len(chunk) > up["total"]:
                            return self.reply(413, {"detail": "Chunk exceeds declared total_size"})
                        up["data"].extend(chunk)
                        have = len(up["data"])
                if mismatch:
                    data = json.dumps({"detail": "Offset mismatch. Expected %d" % have}).encode()
                    self.send_response(409)
                    self.send_header("Content-Type", "application/json")
                    self.send_header("Upload-Offset", str(have))
                    self.send_header("Content-Length", str(len(data)))
                    self.end_headers()
                    self.wfile.write(data)
                    return 409
                return self.reply(200, {"upload_id": upload_id, "offset": have,
                                        "total_size": up["total"]})
            if method == "POST" and rest == "complete":
                self.raw_body()
                with state.lock:
                    if len(up["data"]) != up["total"]:
                        short = len(up["data"])
                    else:
                        short = None
                        state.resumable.pop(upload_id, None)
                        made = upload_record(user, up["name"], up["mime"], up["data"], state)
                        record = state.files[made["id"]]
                if short is not None:
                    return self.reply(409, {"detail": "Upload incomplete: %d/%d bytes received"
                                                      % (short, up["total"])})
                self.uploaded(record)
                return self.reply(200, made)
            return self.reply(404, {"detail": "Not Found"})

        # --- calls (txwtf/api/calls.py and core/calls.py, its C1), as components/calls.ari uses them --
        # A call: {id, conv, group, creator, video, state (ringing, active, ended), end_reason,
        # members {username: ringing|accepted|declined|missed|left}}. Its events go as
        # core/calls.py sends them, each to a member's own events.user.<id>.
        def call_view(self, call):
            return {"id": call["id"], "conversation_id": call["conv"], "group": call["group"],
                    "creator_id": names_to_id(call["creator"]), "video": call["video"],
                    "state": call["state"], "end_reason": call.get("end_reason"),
                    "created_at": "2026-12-19T12:00:00", "answered_at": None, "ended_at": None,
                    "members": [dict(call_brief(n), state=st) for n, st in call["members"].items()]}

        def call_emit(self, event_type, names, data):
            """One call event to each of names' sockets on their events.user.<id>. The caller
            holds state.lock, so the log's line waits in self.emitted (call_logged)."""
            for name in names:
                uid = names_to_id(name)
                self.to_sockets(name, tx_event(event_type, "call", f"events.user.{uid}", uid, data),
                                channel=f"events.user.{uid}")
            self.emitted = getattr(self, "emitted", []) + [{"call_event": event_type,
                                                            "to": sorted(names)}]

        def call_logged(self, out):
            """The events call_emit sent, logged once state.lock is let go; then out (status,
            body), answered."""
            for entry in getattr(self, "emitted", []):
                state.log(entry)
            self.emitted = []
            return self.reply(*out)

        def call_ring(self, call, blocked_present=False):
            """call.ringing to each member rung, as core/calls.py's _ring."""
            present = [n for n, st in call["members"].items() if st in ("accepted", "ringing")]
            for name, st in call["members"].items():
                if st == "ringing":
                    self.call_emit("call.ringing", [name], {
                        "call": call["id"], "conversation": call["conv"],
                        "from": call_brief(call["creator"]), "video": call["video"],
                        "group": call["group"], "members": [call_brief(n) for n in present],
                        "expires_in": 30, "blocked_present": bool(blocked_present)})

        def call_updated(self, call, extra=None):
            self.call_emit("call.updated", list(call["members"]),
                           dict({"call": call["id"], "state": call["state"],
                                 "members": self.call_view(call)["members"]}, **(extra or {})))

        def call_settle(self, call, leaver=None):
            """core/calls.py's _settle and _announce: the call ended when it should be (and
            call.ended to its members), else call.updated."""
            ms = call["members"]
            accepted = [n for n, st in ms.items() if st == "accepted"]
            ringing = [n for n, st in ms.items() if st == "ringing"]
            reason = None
            if call["state"] == "active":
                if not accepted or (len(accepted) < 2 and not ringing):
                    reason = "hangup"
            elif leaver == call["creator"] or not accepted:
                reason = "hangup"
            elif not ringing:
                rung = [st for n, st in ms.items() if n != call["creator"] and st in ("declined", "missed")]
                reason = "declined" if rung and all(st == "declined" for st in rung) else "no_answer"
            if reason is None:
                self.call_updated(call)
                return
            call["state"], call["end_reason"] = "ended", reason
            for n, st in ms.items():
                ms[n] = {"ringing": "missed", "accepted": "left"}.get(st, st)
            self.call_emit("call.ended", list(ms), {"call": call["id"], "reason": reason})

        def call_token(self, call, user, body):
            """accept's and /token's answer: {call, token, relay_url, expires}."""
            media = (body or {}).get("media") or ("video" if call["video"] else "audio")
            if not call["video"]:
                media = "audio"  # an audio call's token is audio whatever is asked
            u = USERS.get(user, {})
            subject = f"guest:{user}" if u.get("is_guest") else u.get("id")
            relay = state.call_cfg["answer_relay_url"] or state.call_cfg["relay_url"]
            return ({"call": call["id"],
                     "token": call_token(call["id"], subject, u.get("name") or user,
                                         u.get("is_guest"), body["device_key"], media, relay),
                     "relay_url": relay,
                     "expires": int(time.time()) + 120})

        def calls_route(self, method, path, user):
            """POST /calls; .../accept, /decline, /leave, /token: TX.WTF's answers and events,
            with what /stub/calls sets (refuse: 403 CallUnavailable, 409 CallBusy or 429 for a
            start; token_refuse: 409 CallEnded for /token)."""
            body = self.json_body() if method in ("POST", "PUT") else None
            cfg = state.call_cfg
            if method == "POST" and path == "/calls":
                if cfg["refuse"] == 403:
                    return self.reply(403, {"detail": "This call is unavailable (CallUnavailable)"})
                if cfg["refuse"] == 409:
                    return self.reply(409, {"detail": "You're in another call (CallBusy)"})
                if cfg["refuse"] == 429:
                    return self.reply(429, {"detail": "Too many calls started; try again shortly"})
                with state.lock:
                    call, created = self.call_start(user, int((body or {}).get("conversation_id") or 0),
                                                    bool((body or {}).get("video")))
                    out = (403, {"detail": "This call is unavailable (CallUnavailable)"}) if call is None \
                        else (200, dict(self.call_view(call), created=created))
                if call is not None:
                    state.log({"call_start": call["id"], "by": user, "video": call["video"],
                               "created": created})
                return self.call_logged(out)
            m = CALL_ACT.fullmatch(path)
            if not m or method != "POST":
                return self.reply(405, {"detail": "Method Not Allowed"})
            call = state.calls.get(m.group(1))
            if call is None or user not in call["members"]:
                return self.reply(404, {"detail": "No such call (CallNotFound)"})
            act = m.group(2)
            state.log({"call": act, "id": call["id"], "by": user,
                       "device_key": len(str((body or {}).get("device_key", ""))),
                       "media": (body or {}).get("media")})
            if act in ("accept", "token"):
                dk = str((body or {}).get("device_key", ""))
                if not re.fullmatch(r"[A-Za-z0-9_-]{43}", dk):
                    return self.reply(422, {"detail": "device_key: 43 characters of base64url"})
            with state.lock:
                if act == "accept":
                    busy = {"device": "You're in this call on another device (CallBusy)",
                            "other": "Leave your other call first (CallBusy)",
                            "bare": "(CallBusy)"}.get(cfg["accept_refuse"])
                    if busy:
                        out = (409, {"detail": busy})
                    elif call["state"] == "ended":
                        out = (409, {"detail": "This call has ended (CallEnded)"})
                    else:
                        call["members"][user] = "accepted"
                        if len([s for s in call["members"].values() if s == "accepted"]) >= 2:
                            call["state"] = "active"
                        self.call_emit("call.answered_elsewhere", [user],
                                       {"call": call["id"], "state": "accepted", "session": "stub-session"})
                        self.call_updated(call)
                        out = (200, self.call_token(call, user, body))
                elif act == "token":
                    if cfg["token_refuse"] == 409 or call["state"] == "ended" or \
                            call["members"][user] != "accepted":
                        out = (409, {"detail": "You aren't in this call (CallEnded)"})
                    else:
                        out = (200, self.call_token(call, user, body))
                else:
                    out = None
                if out is None and call["state"] != "ended":
                    was = call["members"][user]
                    if act == "decline" or was == "ringing":
                        call["members"][user] = "declined"
                        self.call_emit("call.answered_elsewhere", [user],
                                       {"call": call["id"], "state": "declined", "session": "stub-session"})
                        self.call_settle(call)
                    elif was == "accepted":
                        call["members"][user] = "left"
                        self.call_settle(call, leaver=user)
                if out is None:
                    out = (200, self.call_view(call))
            return self.call_logged(out)

        def call_start(self, user, conv_id, video, blocked_present=False):
            """core/calls.py's start_call: the conversation's live call (created False), or a new
            one, its creator accepted and the others rung. The caller holds state.lock."""
            conv = state.convs.get(conv_id)
            if conv is None or not conv_member(conv, user):
                return None, False
            live = [c for c in state.calls.values() if c["conv"] == conv_id and c["state"] != "ended"]
            if live:
                return live[0], False
            cid = f"stubcall{state.next_call:014d}"  # 22 characters, as txwtf's
            state.next_call += 1
            names = conv.get("members") or [conv["a"], conv["b"]]
            call = {"id": cid, "conv": conv_id, "group": bool(conv.get("group")), "creator": user,
                    "video": video, "state": "ringing", "end_reason": None,
                    "members": {n: ("accepted" if n == user else "ringing") for n in names}}
            state.calls[cid] = call
            self.call_ring(call, blocked_present)
            return call, True

        def stub_call(self, body):
            """POST /stub/call (tests only): what another member does, with TX.WTF's events.
            {do: "ring", from, conversation, video, blocked_present} a call from them (ringing
            the others), -> {call}; {do: "accept"|"decline"|"leave", call, user} that member's;
            {do: "join", call, user, blocked_present} a late join, accepted at once, each member
            told with blocked_present (as core/calls.py's added updates); {do: "sweep", call}
            the ring timing out: the ringing missed, and the call ended no_answer where no one
            but its creator is in it."""
            do = body.get("do")
            who = body.get("user", "grace")
            with state.lock:
                if do == "ring":
                    call, created = self.call_start(body.get("from", "grace"),
                                                    int(body.get("conversation", 900)),
                                                    bool(body.get("video")),
                                                    bool(body.get("blocked_present")))
                    out = (404, {"detail": "no such conversation"}) if call is None \
                        else (200, {"call": call["id"], "created": created})
                    return out
                call = state.calls.get(body.get("call", ""))
                if call is None:
                    return 404, {"detail": "no such call"}
                if do == "accept":
                    call["members"][who] = "accepted"
                    call["state"] = "active"
                    self.call_emit("call.answered_elsewhere", [who],
                                   {"call": call["id"], "state": "accepted", "session": "other"})
                    self.call_updated(call)
                elif do == "decline":
                    call["members"][who] = "declined"
                    self.call_settle(call)
                elif do == "leave":
                    call["members"][who] = "left"
                    self.call_settle(call, leaver=who)
                elif do == "join":
                    call["members"][who] = "accepted"
                    for name in list(call["members"]):
                        self.call_emit("call.updated", [name], {
                            "call": call["id"], "state": call["state"],
                            "members": self.call_view(call)["members"],
                            "blocked_present": bool(body.get("blocked_present")) and name == "ada"})
                elif do == "sweep":
                    ms = call["members"]
                    for n, st in ms.items():
                        if st == "ringing":
                            ms[n] = "missed"
                    if len([s for s in ms.values() if s == "accepted"]) < 2 and call["state"] != "active":
                        call["state"], call["end_reason"] = "ended", "no_answer"
                        for n, st in ms.items():
                            ms[n] = {"accepted": "left"}.get(st, st)
                        self.call_emit("call.ended", list(ms), {"call": call["id"], "reason": "no_answer"})
                    else:
                        self.call_updated(call)
                else:
                    return 400, {"detail": "do: ring, accept, decline, leave, join or sweep"}
                return 200, self.call_view(call)

        # --- direct messages and the E2EE key directory -------------------------------------

        def conv_response(self, c, user):
            ids = {n: USERS.get(n, AUTHORS.get(n, {})).get("id") for n in (c["a"], c["b"])}
            msgs = [m["at"] for m in c["plain"]] + [m["at"] for m in c["sealed"]]
            if c.get("group"):
                return {"id": c["id"], "name": c["name"], "is_group": True,
                        "participant_1_id": None, "participant_2_id": None,
                        "creator_id": ids[c["a"]], "last_message_at": None,
                        "created_at": c["created_at"], "default_message_ttl": None,
                        "is_encrypted": c["encrypted"]}
            return {"id": c["id"], "name": None, "is_group": False,
                    "participant_1_id": ids[c["a"]], "participant_2_id": ids[c["b"]],
                    "creator_id": ids[c["a"]], "last_message_at": max(msgs) if msgs else None,
                    "created_at": c["created_at"], "default_message_ttl": None,
                    "is_encrypted": c["encrypted"]}

        def dm_response(self, c, m):
            sid = USERS.get(m["sender"], AUTHORS.get(m["sender"], {})).get("id")
            return {"id": m["id"], "conversation_id": c["id"], "sender_id": sid,
                    "content": m["content"], "content_html": m.get("html"), "created_at": m["at"],
                    "attachments": None, "is_paid_content": False, "price_scrip": None,
                    "is_locked": False, "unlock_count": 0, "reaction_count": 0, "reactions": None,
                    "is_system": False}

        def sealed_response(self, c, m, user):
            """As txwtf/core/e2ee_dm.py's _serialize_message gives it to `user`."""
            sid = USERS.get(m["sender"], AUTHORS.get(m["sender"], {})).get("id")
            mine = m["sender"] == user
            key = m["keys"].get(user)
            return {"id": m["id"], "conversation_id": c["id"], "sender_id": sid,
                    "algorithm": m["algorithm"], "envelope": m["envelope"],
                    "is_paid_content": False, "price_scrip": None, "unlock_count": 0,
                    "is_ephemeral": False, "expires_at": None, "reaction_count": 0,
                    "is_sender": mine, "locked": False, "created_at": m["at"],
                    "ciphertext": m["ciphertext"] if mine or key else None,
                    "wrapped_key": key["wrapped_key"] if key and not mine else None,
                    "header": key["header"] if key and not mine else None}

        def direct(self, method, path, query, user):
            parts = path.strip("/").split("/")
            body = self.json_body() if method in ("POST", "PUT") else {}
            if body is None:
                return self.reply(422, {"detail": "Invalid body"})
            with state.lock:
                # the key directory
                if parts[:2] == ["e2ee", "keys"]:
                    return self.key_directory(method, parts[2:], body, user)
                if parts == ["e2ee", "backup"]:
                    if method == "PUT":
                        state.backups[user] = body
                        return self.reply(200, {"stored": True})
                    if method == "DELETE":
                        return self.reply(200, {"deleted": state.backups.pop(user, None) is not None})
                    if user not in state.backups:
                        return self.reply(404, {"detail": "No key backup (E2EEBackupNotFound)"})
                    return self.reply(200, state.backups[user])
                # conversations
                if parts == ["social", "dm", "conversations"]:
                    if method == "GET":
                        mine = [c for c in state.convs.values() if conv_member(c, user)]
                        out = [self.conv_response(c, user) for c in mine]
                        out.sort(key=lambda c: c["last_message_at"] or c["created_at"], reverse=True)
                        if user == "ivy" and not state.arrived:
                            # grace writes, just after this reply: the next look finds it
                            state.arrived = True
                            state.convs[ARRIVAL["conversation"]]["plain"].append(
                                {"id": state.next_dm, "sender": ARRIVAL["sender"],
                                 "at": ARRIVAL["at"], "content": ARRIVAL["content"],
                                 "html": ARRIVAL["html"]})
                            state.next_dm += 1
                        return self.reply(200, out)
                    other = names_by_id().get(int((query.get("other_user_id") or ["0"])[0]))
                    if other is None:
                        return self.reply(404, {"detail": "User not found"})
                    for c in state.convs.values():
                        if {c["a"], c["b"]} == {user, other}:
                            return self.reply(200, self.conv_response(c, user))
                    c = {"id": state.next_conv, "a": user, "b": other, "encrypted": False,
                         "created_at": "2026-11-01T10:00:00", "plain": [], "sealed": []}
                    state.next_conv += 1
                    state.convs[c["id"]] = c
                    return self.reply(200, self.conv_response(c, user))
                cid = int(parts[3]) if len(parts) > 3 and parts[3].isdigit() else None
                c = state.convs.get(cid)
                if c is None or not conv_member(c, user):
                    return self.reply(403 if c else 404, {"detail": "Conversation not found"})
                other = c["b"] if user == c["a"] else c["a"]
                rest = parts[4:]
                if parts[:2] == ["social", "dm"] and rest == ["messages"]:
                    if method == "GET":
                        if c["encrypted"]:
                            return self.reply(200, [])  # the legacy plaintext is hidden
                        limit = int((query.get("limit") or ["50"])[0])
                        return self.reply(200, [self.dm_response(c, m)
                                                for m in reversed(c["plain"])][:limit])
                    if c["encrypted"]:
                        return self.reply(409, {"detail": "Conversation is end-to-end encrypted "
                                                          "(E2EEConversationEncrypted)"})
                    content = body.get("content") or ""
                    if not content.strip() or len(content) > 4096:
                        return self.reply(422, {"detail": "content: 1 to 4096 characters"})
                    m = {"id": state.next_dm, "sender": user, "at": "2026-11-01T10:30:00",
                         "content": content}
                    state.next_dm += 1
                    c["plain"].append(m)
                    return self.reply(200, self.dm_response(c, m))
                if parts[:2] == ["social", "dm"] and rest == ["read"]:
                    return self.reply(200, {"message": "Marked read"})
                if parts[:2] == ["e2ee", "dm"] and rest == ["encrypt"]:
                    c["encrypted"] = True
                    return self.reply(200, {"conversation_id": c["id"], "is_encrypted": True})
                if parts[:2] == ["e2ee", "dm"] and rest == ["messages"]:
                    if method == "GET":
                        return self.reply(200, {"messages": [self.sealed_response(c, m, user)
                                                             for m in reversed(c["sealed"])]})
                    by = {}
                    for k in body.get("recipient_keys") or []:
                        r = k.get("recipient")
                        name = names_by_id().get(r) if isinstance(r, int) else r
                        by[name] = {"wrapped_key": k.get("wrapped_key"), "header": k.get("header")}
                    if set(by) != {other} or not body.get("ciphertext"):
                        return self.reply(400, {"detail": "recipient_keys must cover exactly the "
                                                          "other participants (E2EERecipientKeyMissing)"})
                    m = {"id": state.next_dm, "sender": user, "at": "2026-11-01T10:30:00",
                         "ciphertext": body["ciphertext"],
                         "algorithm": body.get("algorithm") or "dr-v1",
                         "envelope": body.get("envelope"), "keys": by}
                    state.next_dm += 1
                    c["sealed"].append(m)
                    c["encrypted"] = True
                    return self.reply(200, {"id": m["id"], "conversation_id": c["id"],
                                            "sender_id": USERS[user]["id"], "is_paid_content": False,
                                            "is_ephemeral": False, "created_at": m["at"]})
            return self.reply(404, {"detail": "Not Found"})

        def key_directory(self, method, rest, body, user):
            """POST /e2ee/keys[/one-time], GET /e2ee/keys/me, GET /e2ee/keys/{username}."""
            if method == "POST" and rest == []:
                old = state.keys.get(user)
                same = old and old["identity_key_ed25519"] == body.get("identity_key_ed25519")
                spk = body.get("signed_prekey") or {}
                if not (isinstance(spk, dict) and spk.get("public_key") and spk.get("signature")
                        and body.get("identity_key_ed25519") and body.get("identity_key_x25519")):
                    return self.reply(400, {"detail": "Invalid key material (E2EEInvalidKeyMaterial)"})
                # a new identity wipes the old one's prekeys, as txwtf's publish_identity does
                opks = (old["opks"] if same else []) + list(body.get("one_time_prekeys") or [])
                state.keys[user] = {"identity_key_ed25519": body["identity_key_ed25519"],
                                    "identity_key_x25519": body["identity_key_x25519"],
                                    "registration_id": body.get("registration_id") or 0,
                                    "signed_prekey": spk, "opks": opks}
                return self.reply(200, {"published": True, "available_one_time_prekeys": len(opks)})
            if method == "POST" and rest == ["one-time"]:
                k = state.keys.get(user)
                if not k:
                    return self.reply(404, {"detail": "No published keys (E2EEKeysNotFound)"})
                added = list(body.get("one_time_prekeys") or [])
                k["opks"] += added
                return self.reply(200, {"added": len(added),
                                        "available_one_time_prekeys": len(k["opks"])})
            if method == "GET" and len(rest) == 1:
                name = user if rest[0] == "me" else rest[0]
                if name not in USERS and name not in AUTHORS:
                    return self.reply(404, {"detail": "User not found"})
                k = state.keys.get(name)
                if not k:
                    return self.reply(404 if rest[0] == "me" else 409,
                                      {"detail": "No published keys (E2EEKeysNotFound)"})
                out = {"user_id": USERS.get(name, AUTHORS.get(name, {})).get("id"), "username": name,
                       "registration_id": k["registration_id"],
                       "identity_key_ed25519": k["identity_key_ed25519"],
                       "identity_key_x25519": k["identity_key_x25519"],
                       "signed_prekey": k["signed_prekey"]}
                if rest[0] != "me":  # a bundle for another user consumes one one-time prekey
                    out["one_time_prekey"] = k["opks"].pop(0) if k["opks"] else None
                out["available_one_time_prekeys"] = len(k["opks"])
                return self.reply(200, out)
            return self.reply(404, {"detail": "Not Found"})

        def create_post(self, user):
            """POST /social/posts (PostCreate): a post, a reply (reply_to_id) or a repost, with
            the files the user uploaded that attachment_ids names."""
            body = self.json_body()
            if body is None:
                return self.reply(422, {"detail": "Invalid body"})
            attached = []
            for fid in body.get("attachment_ids") or []:
                with state.lock:
                    f = state.files.get(fid) if isinstance(fid, int) else None
                if f is None or f["user"] != user:
                    return self.reply(404, {"detail": "Attachment %s not found" % fid})
                attached.append({"id": fid, "filename": f["name"], "mime_type": f["mime"],
                                 "file_size": len(f["data"]), "url": f["url"],
                                 "preview_url": None, "display_order": len(attached),
                                 "alt_text": None, "description": None, "deleted": False})
            content = body.get("content") or ""
            if len(content) > 4096:
                return self.reply(422, {"detail": "content: at most 4096 characters"})
            repost = None
            if body.get("repost_id") is not None:
                repost = next((p for p in all_posts() if p["id"] == body["repost_id"]), None)
                if repost is None:
                    return self.reply(404, {"detail": "Post not found"})
            elif not content.strip() and not attached:
                return self.reply(400, {"detail": "A post needs content or attachments"})
            with state.lock:
                pid = state.next_id
                state.next_id += 1
                made = post(user, pid, "2026-10-31T09:00:00", content, body.get("reply_to_id"),
                            repost=repost, attachments=attached)
                state.made.insert(0, made)
            return self.reply(201, post_response(made, user))

        def sign_in(self, username):
            if ADMIN and ADMIN.disabled(username):
                # as txwtf's authorized_session_launch refuses it (after the code too, for one
                # disabled while its code was out)
                return self.reply(400, {"detail": f"Disabled user {USERS[username]['id']} (DisabledUser)"})
            with state.lock:
                state.live[token_of(username)] = username
            return self.reply(200, login_response(username))

        def login(self):
            body = self.json_body()
            if body is None or not isinstance(body.get("username"), str) or not isinstance(
                body.get("password"), str
            ):
                return self.reply(
                    422,
                    {"detail": [{"loc": ["body"], "msg": "Field required", "type": "missing"}]},
                )
            username = body["username"]
            # the session's length the client asked for (txwtf's expire_delta, seconds; an hour
            # when it sends none), for the tests to check
            state.log({"login": username, "expire_delta": body.get("expire_delta")})
            if username not in USERS:
                return self.reply(400, {"detail": "Access denied! (UserDoesNotExist)"})
            if USERS[username].get("shadow"):  # signs in at its home instance only
                return self.reply(400, {"detail": "Access denied! (UserPasswordIncorrect)"})
            if body["password"] != USERS[username].get("password", PASSWORD):
                return self.reply(400, {"detail": "Access denied! (UserPasswordIncorrect)"})
            # The emailed code, where the account has it (an administrator may have turned it
            # off: stub_admin). A disabled account gets none, as txwtf's execute_login: it is
            # refused here (sign_in), after the password.
            uses_code = ADMIN.uses_code(username) if ADMIN else USERS[username]["login_2fa_email_enabled"]
            if uses_code and not (ADMIN and ADMIN.disabled(username)):
                return self.reply(
                    200,
                    {
                        "two_factor_required": True,
                        "method": "email",
                        "challenge": CHALLENGES[username][0],
                        "expires_in": 300,
                    },
                )
            return self.sign_in(username)

        def register(self):
            """POST /user/register, as txwtf's register_user checks it (the detail is "message
            (Code)", 400): an invite code where sign-up is invite-only, the passwords alike and
            long enough, an address and a username no one has, a username txwtf's
            valid_identifier takes. The new account signs in with its own password, and, as
            txwtf's registration does, is "emailed" a code to verify its address."""
            b = self.json_body()
            if b is None:
                return self.reply(422, {"detail": "a JSON object"})
            for k in ("username", "password", "verify_password", "name", "email"):
                if not isinstance(b.get(k), str):
                    return self.reply(422, {"detail": [{"loc": ["body", k], "msg": "Field required",
                                                        "type": "missing"}]})
            username, email, code = b["username"], b["email"], b.get("invite_code")
            if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
                return self.reply(422, {"detail": [{"loc": ["body", "email"], "type": "value_error",
                                                    "msg": "value is not a valid email address"}]})
            invite_only = bool(ADMIN and ADMIN.invite_only)
            if invite_only and not code:
                return self.reply(400, {"detail": "Registration requires an invite code (InviteRequired)"})
            if code:
                ok, why = ADMIN.invite_check(code) if ADMIN else (False, "Invalid invite code")
                if not ok:
                    return self.reply(400, {"detail": f"{why} (InvalidInviteCode)"})
            if b["password"] != b["verify_password"]:
                return self.reply(400, {"detail": "Password mismatch! (PasswordMismatch)"})
            if len(b["password"]) < 8:
                return self.reply(400, {"detail": "length should be at least 8 (PasswordTooShort)"})
            with state.lock:
                if any(u.get("email") == email for u in USERS.values()):
                    return self.reply(400, {"detail": "Email address already exists (EmailExists)"})
                if not IDENTIFIER.match(username):
                    return self.reply(400, {"detail": f"Invalid identifier {username} (InvalidIdentifier)"})
                if username in USERS or username in AUTHORS:
                    return self.reply(400, {"detail": "Username already exists (UsernameExists)"})
                state.next_user += 1
                USERS[username] = {
                    "id": state.next_user, "name": b["name"], "email": email, "description": None,
                    "post_count": 0, "created_time": "2026-11-26T12:00:00",
                    "login_2fa_email_enabled": False, "force_password_change": False,
                    "balance": "0E-10", "runway_days": None, "cents": 0, "groups": ["users"],
                    "password": b["password"], "email_verified": False,
                }
                state.verify_sent.add(username)
            if code and ADMIN:
                ADMIN.invite_use(code)
            state.log({"register": {"username": username, "name": b["name"], "email": email,
                                    "invite_code": code}})
            state.log({"email_verify_sent": username, "to": email})
            return self.reply(200, login_response(username)["user"])

        def guest_login(self):
            """POST /guest/login {device_key, challenge, signature}: the challenge spent first, then
            the signature checked; the key's guest (made on first use) signed in. Every refusal is
            one 401, as TX.WTF's."""
            b = self.json_body()
            key, challenge, sig = b.get("device_key", ""), b.get("challenge", ""), b.get("signature", "")
            with state.lock:
                live = state.guest_challenges.pop(challenge, 0) > time.time()
            try:
                good = live and ed25519_verify(
                    b64url_decode(key), GUEST_SIGNED + ISSUER[0].encode() + b"\0" + challenge.encode(),
                    b64url_decode(sig))
            except ValueError:
                good = False
            if not good:
                state.log({"guest_login_refused": bool(live)})
                return self.reply(401, {"detail": "Guest sign-in refused (GuestLoginRefused)"})
            with state.lock:
                name = state.guests.get(key)
                if name is None:
                    h = hashlib.sha256(key.encode()).hexdigest()
                    name = "guest-" + h[:12]
                    state.next_user += 1
                    USERS[name] = {
                        "id": state.next_user, "name": "guest-" + h[:4],
                        "email": name + "@guest.invalid", "description": None, "post_count": 0,
                        "created_time": "2026-12-14T12:00:00", "login_2fa_email_enabled": False,
                        "force_password_change": False, "balance": "0E-10", "runway_days": None,
                        "cents": 0, "groups": ["guests"], "is_guest": True,
                    }
                    state.guests[key] = name
                state.live[token_of(name)] = name
            state.log({"guest_login": name})
            return self.reply(200, login_response(name))

        # --- live updates: /ws/events, and what the tests push through it -------------------
        def push(self, body):
            """A notification for ada, now, sent to each of her sockets (POST /stub/push)."""
            kind = body.get("type", "reply")
            sender = body.get("from", "grace")
            conv = int(body.get("conversation_id", 900))
            text = body.get("text", "")
            with state.lock:
                nid = state.next_notification
                state.next_notification += 1
                if kind == "direct_message":
                    c = state.convs[conv]
                    c["plain"].append({"id": state.next_dm, "sender": sender,
                                       "at": time.strftime("%Y-%m-%dT%H:%M:%S"), "content": text})
                    state.next_dm += 1
                    message = f"New message from {sender}: {text[:47]}"
                    related, related_type = conv, "conversation"
                else:
                    message = body.get("message", "Grace Hopper liked your post")
                    related, related_type = int(body.get("related_id", 314)), "post"
                note = {"id": nid, "notification_type": kind, "message": message,
                        "related_id": related, "related_type": related_type,
                        "created_at": time.strftime("%Y-%m-%dT%H:%M:%S"), "viewed": False}
                NOTIFICATIONS.insert(0, note)
                event = tx_event("stream.message", "user", "notifications.user.1", 1,
                                 {"notification_id": nid, "notification_type": kind,
                                  "message": message, "related_id": related,
                                  "related_type": related_type, "created_at": note["created_at"]},
                                 {"event_subtype": "notification.created"})
                if body.get("typed"):
                    event["type"] = "event"  # as this stub sent them before: nicotina takes both
                sent = self.to_sockets("ada", event, channel="notifications.user.1")
            state.log({"pushed": kind, "to_sockets": sent})
            return self.reply(200, {"notification_id": nid, "sockets": sent})

        def push_event(self, body):
            """Any event for a user (ada unless "user" names another), now, on their
            events.user.<id> as TX.WTF sends it (POST /stub/event): only to their sockets that
            hold that channel."""
            who = body.get("user", "ada")
            uid = names_to_id(who)
            event = tx_event(body.get("event_type", "call.ringing"), body.get("category", "call"),
                             f"events.user.{uid}", uid, body.get("data") or {})
            with state.lock:
                sent = self.to_sockets(who, event, channel=f"events.user.{uid}")
            state.log({"event": event["event_type"], "to_sockets": sent})
            return self.reply(200, {"sockets": sent})

        def to_sockets(self, user, event, channel=None):
            """Queue EVENT on USER's sockets (those holding CHANNEL, when one is named); how many.
            The caller holds state.lock."""
            sent = 0
            for who, q, *held in state.sockets:
                if who == user and (channel is None or channel in (held[0] if held else ())):
                    q.put(event)
                    sent += 1
            return sent

        def ws_send(self, data, opcode=0x1):
            """One frame, unmasked, as a server sends it."""
            n = len(data)
            head = bytes([0x80 | opcode])
            if n < 126:
                head += bytes([n])
            elif n < 65536:
                head += bytes([126]) + struct.pack("!H", n)
            else:
                head += bytes([127]) + struct.pack("!Q", n)
            self.wfile.write(head + data)
            self.wfile.flush()

        def ws_read(self):
            """One frame from the client (masked): (opcode, payload), or None when it's gone."""
            head = self.rfile.read(2)
            if len(head) < 2:
                return None
            opcode, n = head[0] & 0x0F, head[1] & 0x7F
            if n == 126:
                n = struct.unpack("!H", self.rfile.read(2))[0]
            elif n == 127:
                n = struct.unpack("!Q", self.rfile.read(8))[0]
            mask = self.rfile.read(4) if head[1] & 0x80 else b"\0\0\0\0"
            data = bytes(b ^ mask[i % 4] for i, b in enumerate(self.rfile.read(n)))
            return opcode, data

        def silent_relay(self):
            """GET /stub/relay (a call's relay_url, set by POST /stub/calls): a WebSocket that is
            taken and never answered, so a call joined there stays connecting until it is left."""
            key = self.headers.get("Sec-WebSocket-Key", "")
            accept = base64.b64encode(hashlib.sha1(
                (key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest()).decode()
            self.wfile.write(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                              "Connection: Upgrade\r\nSec-WebSocket-Accept: " + accept +
                              "\r\n\r\n").encode())
            self.wfile.flush()
            self.close_connection = True
            state.log({"method": "GET", "path": "/stub/relay", "status": 101})
            if state.call_cfg["relay_drop"]:  # the link lost at once
                self.ws_send(struct.pack("!H", 1011) + b"relay restarting", 0x8)
                state.log({"relay_dropped": True})
                return
            while True:
                frame = self.ws_read()
                if frame is None or frame[0] == 0x8:
                    break
            state.log({"relay_closed": True})

        def websocket(self):
            """GET /ws/events: a ticket's user's notifications, as they come."""
            query = parse_qs(self.path.partition("?")[2])
            ticket = (query.get("ticket") or [""])[0]
            with state.lock:
                user = state.tickets.pop(ticket, None)  # single use
            key = self.headers.get("Sec-WebSocket-Key", "")
            accept = base64.b64encode(hashlib.sha1(
                (key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest()).decode()
            # by hand: BaseHTTPRequestHandler answers HTTP/1.0, and a 101 must be HTTP/1.1
            self.wfile.write(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                              "Connection: Upgrade\r\nSec-WebSocket-Accept: " + accept +
                              "\r\n\r\n").encode())
            self.wfile.flush()
            self.close_connection = True
            state.log({"method": "GET", "path": "/ws/events", "status": 101,
                       "authorization": "ticket" if user else "refused", "user": user})
            if not user:
                self.ws_send(struct.pack("!H", 4001) + b"Invalid or expired ticket", 0x8)
                return
            q = queue.Queue()
            uid = names_to_id(user)
            # the channels asked for, as txwtf's filter_channels keeps them: this user's own
            # notifications.user.<id> and events.user.<id>
            asked = [c for c in (query.get("channels") or [""])[0].split(",") if c]
            held = [c for c in asked if c in (f"notifications.user.{uid}", f"events.user.{uid}")]
            with state.lock:
                state.sockets.append((user, q, held))
                # --ring USER:CONV: the conversation's other member calls, each time a socket of
                # USER's holds their events.user.<id> (sent after "connected", from the queue);
                # the last run's call there, left live, ended first
                ring = state.ring_on_connect
                if ring and ring[0] == user and f"events.user.{uid}" in held:
                    conv = state.convs.get(ring[1])
                    if conv:
                        for c in state.calls.values():
                            if c["conv"] == ring[1]:
                                c["state"], c["end_reason"] = "ended", "hangup"
                        caller = [n for n in (conv.get("members") or [conv["a"], conv["b"]]) if n != user][0]
                        self.call_start(caller, ring[1], False)
            state.log({"ws_channels": asked, "held": held, "user": user})
            for entry in getattr(self, "emitted", []):
                state.log(entry)
            self.emitted = []
            # traffic.live (txwtf/api/websocket.py): allowed by the permission at connect; while
            # held, pushed at once and every 10 s, the permission read again each time
            allowed = bool(ADMIN and ADMIN.traffic_viewer(user))
            traffic_next = None  # when the next push is due, while subscribed
            try:
                self.ws_send(json.dumps({"type": "connected", "user_id": uid,
                                         "channels": held}).encode())
                while True:
                    try:
                        item = q.get(timeout=0.2)
                    except queue.Empty:
                        item = False
                    if item is None:  # /stub/drop
                        self.ws_send(struct.pack("!H", 1001) + b"Going away", 0x8)
                        return
                    if item == "traffic":  # /stub/traffic's push: now
                        if traffic_next is not None:
                            traffic_next = 0
                    elif item:
                        self.ws_send(json.dumps(item).encode())
                    if traffic_next is not None and time.time() >= traffic_next and \
                            not state.traffic_paused:
                        if ADMIN.traffic_viewer(user):
                            self.ws_send(json.dumps({"type": "traffic.live",
                                                     "data": dict(stub_admin.TRAFFIC_LIVE)}).encode())
                            state.log({"ws_traffic": "pushed", "user": user})
                            traffic_next = time.time() + 10
                        else:
                            self.ws_send(json.dumps({"type": "unsubscribed",
                                                     "channel": "traffic.live",
                                                     "reason": "permission"}).encode())
                            state.log({"ws_traffic": "unsubscribed", "reason": "permission",
                                       "user": user})
                            traffic_next = None
                    if select.select([self.connection], [], [], 0)[0]:
                        frame = self.ws_read()
                        if frame is None or frame[0] == 0x8:
                            return
                        if frame[0] == 0x9:
                            self.ws_send(frame[1], 0xA)
                        elif frame[0] == 0x1:
                            try:
                                msg = json.loads(frame[1])
                            except ValueError:
                                msg = {}
                            kind = msg.get("type") if isinstance(msg, dict) else None
                            if kind == "ping":
                                self.ws_send(b'{"type": "pong"}')
                            elif kind == "subscribe" and msg.get("channel") == "traffic.live":
                                if allowed:
                                    self.ws_send(json.dumps({"type": "subscribed",
                                                             "channel": "traffic.live"}).encode())
                                    traffic_next = 0
                                    state.log({"ws_traffic": "subscribed", "user": user})
                                else:
                                    self.ws_send(json.dumps({
                                        "type": "error",
                                        "message": "Channel not allowed: traffic.live"}).encode())
                                    state.log({"ws_traffic": "refused", "user": user})
                            elif kind == "unsubscribe" and msg.get("channel") == "traffic.live":
                                traffic_next = None
                                self.ws_send(json.dumps({"type": "unsubscribed",
                                                         "channel": "traffic.live"}).encode())
                                state.log({"ws_traffic": "unsubscribed", "user": user})
            except (BrokenPipeError, ConnectionResetError, OSError) as e:
                state.log({"ws": "lost", "user": user, "error": type(e).__name__})
                return
            finally:
                with state.lock:
                    state.sockets = [x for x in state.sockets if x[1] is not q]
                state.log({"ws": "closed", "user": user})

        def login_2fa(self):
            body = self.json_body() or {}
            for username, (challenge, code) in CHALLENGES.items():
                if body.get("challenge") == challenge and body.get("code") == code:
                    return self.sign_in(username)
            return self.reply(
                400, {"detail": "Invalid or expired verification code (LoginChallengeInvalid)"}
            )

        def run(self, method):
            path = self.path.partition("?")[0]
            if method == "GET" and path.endswith("/ws/events") and \
                    self.headers.get("Upgrade", "").lower() == "websocket":
                return self.websocket()
            if method == "GET" and path == "/stub/relay" and \
                    self.headers.get("Upgrade", "").lower() == "websocket":
                return self.silent_relay()
            status, user = self.handle_one(method)
            state.log(
                {
                    "method": method,
                    "path": self.path,
                    "status": status,
                    "authorization": "valid" if user else (
                        "none" if not self.headers.get("Authorization") else "rejected"
                    ),
                    "user": user,
                }
            )

        def end_headers(self):
            # --cors: a page on another origin may call it, as tx.wtf answers cyberpcangel.com's
            if CORS and self.headers.get("Origin"):
                self.send_header("Access-Control-Allow-Origin", self.headers["Origin"])
                self.send_header("Vary", "Origin")
            super().end_headers()

        def do_OPTIONS(self):
            # a CORS preflight: any method, the headers nicotina's requests carry
            self.send_response(204 if CORS else 405)
            if CORS:
                self.send_header("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")
                self.send_header("Access-Control-Allow-Headers",
                                 self.headers.get("Access-Control-Request-Headers", "*"))
                self.send_header("Access-Control-Max-Age", "600")
            self.send_header("Content-Length", "0")
            self.end_headers()

        def do_GET(self):
            self.run("GET")

        def do_POST(self):
            self.run("POST")

        def do_DELETE(self):
            self.run("DELETE")

        def do_PATCH(self):
            self.run("PATCH")

        def do_PUT(self):
            self.run("PUT")

    return Handler


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=0, help="0 picks a free port")
    ap.add_argument("--port-file", help="write the port here once listening")
    ap.add_argument("--log", help="append one JSON line per request here")
    ap.add_argument(
        "--signed-in",
        action="append",
        default=[],
        metavar="USER",
        help="start with USER's token live, as if they had signed in earlier",
    )
    ap.add_argument(
        "--mail-api",
        choices=["0.4", "next"],
        default="0.4",
        help="the /mail routes txwtf 0.4.0 has, or those and the ones nicotina proposes "
        "(tests/stub_mail.py)",
    )
    ap.add_argument("--no-live", action="store_true",
                    help="no /ws/ticket (404), as a txwtf without live updates for clients")
    ap.add_argument("--apps", metavar="DIR",
                    help="serve DIR's files at GET /apps/NAME (an .aria as an application's pack)")
    ap.add_argument("--web-csp", metavar="POLICY",
                    help="serve --web's files with this Content-Security-Policy, as a site does")
    ap.add_argument("--cors", action="store_true",
                    help="answer a page on another origin: CORS headers and preflights")
    ap.add_argument("--web", metavar="DIR",
                    help="serve DIR's tree at GET /web/PATH (a browser page at the site's origin)")
    ap.add_argument("--media-feed", metavar="DIR",
                    help="DIR/feed.json's posts, with DIR's pictures, at the top of the home feed")
    ap.add_argument("--ring", metavar="USER:CONV",
                    help="each time a live socket of USER's holds their events.user.<id>, the "
                         "other member of conversation CONV calls them (call.ringing): the "
                         "incoming-call dialog's snapshots")
    ap.add_argument("--title", metavar="TITLE",
                    help="the site's title (/site/title, /social/site-info), as its admin set it; "
                    "{host} stands for the stub's own host and port")
    ap.add_argument("--post-html-file", metavar="FILE",
                    help="once FILE exists, a post of charles's at the top of the home feed, its "
                    "text FILE's HTML")
    args = ap.parse_args()

    global LIVE, ADMIN, MAIL, NO_LIVE, APPS, POST_HTML_FILE, WEB, CORS, WEB_CSP, MEDIA_FEED
    NO_LIVE = args.no_live
    APPS = os.path.abspath(args.apps) if args.apps else None
    WEB = os.path.realpath(args.web) if args.web else None
    CORS = args.cors
    WEB_CSP = args.web_csp
    if args.media_feed:
        MEDIA_FEED = os.path.abspath(args.media_feed)
        FEED[:0] = media_feed_posts(MEDIA_FEED)
    POST_HTML_FILE = os.path.abspath(args.post_html_file) if args.post_html_file else None
    state = State(args.log)
    LIVE = state

    def blob_of(kind, name):
        if kind == "picture":  # a post's picture, drawn for this name
            return picture("/uploads/media/" + name) or png(
                160, 120, lambda x, y: (60, 140, 200) if (x // 16 + y // 16) % 2 else (230, 225, 210))
        if kind == "pdf":
            return b"%PDF-1.4\n% nicotina mail test\n%%EOF\n"
        with open(os.path.join(FIXTURES, kind), "rb") as f:
            return f.read()

    def save_file(user, name, mime, data):
        with state.lock:
            return upload_record(user, name, mime, data, state)

    def file_of(fid):
        with state.lock:
            return state.files.get(fid)

    MAIL = stub_mail.Mail(args.mail_api, blob_of, save_file, file_of, state.log)
    ADMIN = stub_admin.Admin(
        {**USERS, **AUTHORS},
        avatar_of=lambda n: (USERS.get(n) or AUTHORS[n]).get("avatar_url", DEFAULT_AVATAR),
        posts_of=lambda n: USERS[n]["post_count"] if n in USERS
        else sum(1 for p in all_posts() if p["author"] == n),
        public_config=PUBLIC_CONFIG)
    for user in args.signed_in:
        state.live[TOKENS[user]] = user
    if args.ring:
        who, _, conv = args.ring.partition(":")
        state.ring_on_connect = (who, int(conv))
    server = ThreadingHTTPServer((args.host, args.port), make_handler(state))
    port = server.server_address[1]
    state.call_cfg["relay_url"] = f"ws://{args.host}:{port}/stub/relay"
    if args.title is not None:
        ADMIN.site["title"] = args.title.replace("{host}", f"{args.host}:{port}")
    if args.port_file:
        with open(args.port_file + ".tmp", "w") as f:
            f.write(str(port))
        os.replace(args.port_file + ".tmp", args.port_file)
    print(f"stub txwtf on http://{args.host}:{port}", file=sys.stderr, flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
