"""The stub TX.WTF instance's admin endpoints (tests/stub_txwtf.py), for nicotina's Admin view.

Python stdlib only, like the stub. The shapes follow txwtf's routes and models (txwtf/api,
txwtf/api/model.py): UserListResponse, UserProfileResponse, Group, GroupAssociation, the member
dicts of get_groups_members, InviteCodeResponse, InviteOnlyModeResponse and SystemLogResponse.

  GET  /user/list?limit=&offset=&username=&name=&email=&email_domain=&group_id=&order_by=
       &order_desc=            the accounts, a page at a time (UserListRead): limit at most 200,
                               username, name and email a part of it in any case, email_domain
                               the address's end, group_id its members, order_by id, username,
                               name, email, created_time, last_login or engagement_score
  PUT  /user/update            {user_id, enabled | login_2fa_email_enabled} -> the profile
  PUT  /group/user/sysadmin    {user_id, is_admin} -> the profile
  GET  /group/all, GET /group/?group_id=, GET /group/members?group_id=
  POST /group/                 {group_name, description} -> the Group
  DELETE /group/?group_name=   null
  POST /group/user, DELETE /group/user (a JSON body), PUT /group/user/admin
                               {group_id, user_id, is_group_admin}
  GET  /perms/codes            every permission's name and code (public, as txwtf's)
  GET  /group/perms?group_id=  the codes a group grants its members
  POST /perms/                 {group_id, permission_codes} -> the GroupPermissions made
  DELETE /perms/?group_id=     a JSON list of codes in the body -> null
  GET  /invite/mode, PUT /invite/mode {invite_only}
  GET  /invite/codes?include_inactive=&limit=&offset=   the signed-in admin's own codes
  POST /invite/codes {max_uses, note}; DELETE /invite/codes/{id}; POST /invite/codes/{id}/reactivate
  GET  /site/title, /site/description, /site/timezone, /site/default_user_group,
       /site/admin_group, /site/password/..., /site/email_validate_deliverability
                               (public, as txwtf's)
  PUT  /site/title {title}, /site/description {description}, /site/timezone {timezone},
       /site/default_user_group and /site/admin_group {group_name}, /site/password/min_length
       and max_length {length}, /site/password/special_symbols {symbols},
       /site/password/<rule>_enabled and /site/email_validate_deliverability {enabled: 0 or 1}:
       as txwtf, only the value's type is checked (a 422), never the value (a time zone
       IANA doesn't have, a group that isn't, a minimum above the maximum are all taken)
  GET  /email/settings, PUT it {email_enabled, smtp_host, smtp_port, ...}: the site's mail
       servers (EmailSettingsResponse, the passwords never sent back)
  GET  /admin/federation/settings, PUT it {enabled, local_domain, peering_policy}: federation
       (FederationSettingsResponse); 403 AccessDenied for anyone but an administrator
  GET  /logs/?limit=&offset=&order_desc=&event_code=&user_id=   the system log, newest first
  GET  /admin/traffic/live     the last complete minute (TrafficLiveResponse)
  GET  /admin/traffic/series?name=&from=&to=&step=&labels=&group_by=
                               one series over a range (TrafficSeriesResponse), made up the same
                               way each run from each bucket's distance to `to`
  GET  /admin/traffic/top?by=&hours=&limit=   the busiest values of a label (TrafficTopResponse)
  GET  /admin/traffic/country-policy, PUT it {mode, countries, admit_unknown, exempt_federation,
       exempt_backchannel, exempt_users}: the country policy (CountryPolicyResponse); it is
       only kept here, never applied
  GET  /admin/traffic/public, PUT it {enabled, hidden_sections, min_clients, max_countries}: what
       /stats/public shows (PublicStatsConfigResponse), which the stub's /stats/public follows
  GET  /perms/user?user_id=    the account's permission codes: its own (UserReadPermissionsSelf,
                               every account's) or, for an administrator, anyone's

Only an administrator (ada, is_admin) may use them, except the traffic's live, series and top,
which mary may use too: she is in txwtf's site_admin group (StatsTrafficView), and no
administrator. Anyone else gets what txwtf answers for a missing permission: 401 {"detail":
"Access Denied!! (AccessDenied)"} (map_txwtf_errors maps AccessDenied to 401, so a client must not
take every 401 for an expired session), and from the /admin/traffic/ routes 403 with the same
detail (their routers map AccessDenied to 403). A query or body of the wrong type gets FastAPI's
422, its detail a list ({type, loc, msg, input}); a value out of range txwtf checks itself, a 400
with a string. While the stub refuses a country (its POST /stub/public-stats refuse), the
/admin/traffic/ routes answer 403 CountryRefused as txwtf's country policy does. What an admin
changes holds for the stub's run: a disabled account can't sign in (400 "Disabled user N
(DisabledUser)", as authorized_session_launch refuses it) and its tokens stop working, and each
change is a new entry at the top of the system log, as txwtf logs them.
"""

import json
import threading
from datetime import datetime, timedelta, timezone

ACCESS_DENIED = "Access Denied!! (AccessDenied)"

# txwtf's event codes, as the web app names them (EVENT_CODE_NAMES in static/js/app.js).
USER_LOGIN, USER_CREATE, USER_UPDATE, USER_LOGOUT, SETTING_CHANGE = 1, 2, 3, 4, 5
GROUP_CREATE, GROUP_DELETE, GROUP_ADD_USER, GROUP_REMOVE_USER = 8, 9, 10, 11
GROUP_ADD_PERMISSION, GROUP_REMOVE_PERMISSION = 12, 13

# Some of txwtf's permission codes, with their numbers (PermissionCode numbers PermissionCodeInfo's
# names from 1, in order). GET /perms/codes answers these.
PERMISSIONS = {
    "UserRead": 13, "UserReadSelf": 15, "UserWrite": 23, "GroupsRead": 26, "GroupCreate": 29,
    "GroupRemove": 30, "GroupAddUser": 32, "GroupRemoveUser": 34, "GroupAddPermission": 36,
    "GroupRemovePermission": 37, "SiteTitleSet": 89, "SystemLogRead": 130,
    "SystemLogReadSelf": 131, "UserListRead": 132, "StatsUserView": 173,
    "SocialPostCreateAsUser": 255, "SocialPostReadAsUser": 257, "SocialHashtagRead": 296,
    "InviteCodeAdmin": 300, "UserReadPermissionsSelf": 18, "TrafficCountryPolicyGet": 364,
    "TrafficCountryPolicySet": 365, "StatsTrafficView": 367, "TrafficPublicStatsGet": 368,
    "TrafficPublicStatsSet": 369,
}

# txwtf's site_admin group (its codes.py): StatsTrafficView among the site's settings, without
# is_admin. mary is in it here, and no administrator.
SITE_ADMINS = {"mary"}
SITE_ADMIN_GRANTS = ["StatsTrafficView", "SystemLogReadSelf"]

# More accounts, for the accounts' list alone (GET /user/list): fourteen students, older than
# the stub's own, so a terminal's first page (ten) holds the stub's ten and Load more these.
STUDENTS = {f"student{i:02d}": {"id": 100 + i, "name": f"Student {i}",
                                "created_time": f"2024-01-{i:02d}T09:00:00",
                                "email": f"student{i:02d}@school.example"}
            for i in range(1, 15)}

# The system log, newest first: (time, username or None, event code, description, endpoint).
LOG = [
    ("2026-10-30T23:10:04", "alan@peer.example", USER_LOGIN, "Brokered sign-in from peer.example",
     "/user/login/oidc"),
    ("2026-10-30T22:50:12", "grace", USER_LOGIN, "Signed in with the emailed code", "/user/login/2fa"),
    ("2026-10-30T22:41:57", "ada", SETTING_CHANGE, "site description changed", "/site/description"),
    ("2026-10-30T21:05:30", "linus", USER_LOGIN, "Password change required", "/user/login"),
    ("2026-10-30T20:12:44", "mary", USER_UPDATE, "description updated", "/user/update"),
    ("2026-10-30T18:00:00", "ada", GROUP_ADD_USER, "mary added to users", "/group/user"),
    ("2026-10-30T12:00:00", None, 16, "Stats job completed in 2.1 s", None),
    ("2026-10-30T11:59:00", "ada", USER_LOGIN, "Signed in", "/user/login"),
    ("2026-10-29T09:00:00", "ada", GROUP_CREATE, "analysts created", "/group/"),
    ("2026-10-28T08:30:00", "slowpoke", USER_CREATE, "Registered with invite ENGINE-7Q2X",
     "/user/register"),
    ("2026-10-27T07:15:00", "bob@peer.example", USER_CREATE, "Brokered account from peer.example",
     "/user/login/oidc"),
    ("2026-10-26T06:00:00", "grace", USER_LOGOUT, "Signed out", "/user/logout"),
    ("2026-10-25T05:45:00", "ada", SETTING_CHANGE, "site title changed", "/site/title"),
    ("2026-10-24T04:30:00", None, 22, "Retention sweep completed", None),
]

# The groups: the default user group, one more, and the admin group (txwtf's "root").
GROUPS = [
    {"id": 1, "name": "users", "desc": "The default user group", "creator_user_id": 1},
    {"id": 2, "name": "analysts", "desc": "Reads the engine's tables", "creator_user_id": 1},
    {"id": 3, "name": "root", "desc": "The administrators", "creator_user_id": 1},
]
# Each group's members and whether each is its admin. The accounts' own lists (USERS[...]
# ["groups"] in the stub) say the same for users and analysts; root holds ada alone.
MEMBERS = {1: {"ada": False, "grace": False, "mary": False, "bob@peer.example": False, "eve": False,
           "ivy": False},
           2: {"ada": True}, 3: {"ada": True}}
# What each group grants its members (GET /group/perms): the default group a user's, analysts the
# statistics and their own log, root the administration (twelve, two pages of ten).
GRANTS = {
    1: ["UserReadSelf", "SocialPostCreateAsUser", "SocialPostReadAsUser", "SocialHashtagRead"],
    2: ["StatsUserView", "SystemLogReadSelf"],
    3: ["UserRead", "UserWrite", "GroupsRead", "GroupCreate", "GroupRemove", "GroupAddUser",
        "GroupRemoveUser", "GroupAddPermission", "GroupRemovePermission", "SiteTitleSet",
        "SystemLogRead", "UserListRead"],
}

# Ada's own invite codes, newest first (InviteCodeResponse).
INVITES = [
    {"id": 2, "code": "LOOM-4K9D", "creator_user_id": 1, "max_uses": 1, "use_count": 1,
     "is_active": False, "created_at": "2026-10-20T10:00:00", "expires_at": None,
     "note": "for Charles"},
    {"id": 1, "code": "ENGINE-7Q2X", "creator_user_id": 1, "max_uses": 10, "use_count": 3,
     "is_active": True, "created_at": "2026-10-01T09:00:00", "expires_at": "2099-12-31T00:00:00",
     "note": "the lecture"},
    {"id": 3, "code": "OLD-2B8C", "creator_user_id": 1, "max_uses": None, "use_count": 0,
     "is_active": True, "created_at": "2025-12-01T09:00:00", "expires_at": "2026-01-01T00:00:00",
     "note": "last year"},
]

# What /site/... answers, before an admin changes it.
SITE = {
    "title": "TX.WTF",
    "description": "Austin's crypto club, on the web.",
    "timezone": "UTC",
    "default_user_group": "users",
    "admin_group": "root",
    "password/special_symbols": "!@#$%^&*",
    "password/min_length": 8,
    "password/max_length": 128,
    "password/special_symbols_enabled": 0,
    "password/min_length_enabled": 1,
    "password/max_length_enabled": 0,
    "password/digit_enabled": 1,
    "password/upper_enabled": 0,
    "password/lower_enabled": 0,
    "email_validate_deliverability": 1,
}

# PUT /site/KEY's body: the field it takes, and its type (as txwtf's models).
SITE_FIELDS = {
    "title": ("title", str), "description": ("description", str), "timezone": ("timezone", str),
    "default_user_group": ("group_name", str), "admin_group": ("group_name", str),
    "password/special_symbols": ("symbols", str), "password/min_length": ("length", int),
    "password/max_length": ("length", int), "email_validate_deliverability": ("enabled", int),
    **{f"password/{k}_enabled": ("enabled", int)
       for k in ("special_symbols", "min_length", "max_length", "digit", "upper", "lower")},
}

# The site's mail servers (GET /email/settings): EmailSettingsResponse's fields, the passwords
# kept apart (never sent back).
EMAIL = {"email_enabled": True, "smtp_host": "smtp.analytical.example", "smtp_port": 587,
         "smtp_username": "noreply", "smtp_use_tls": True, "smtp_use_ssl": False,
         "smtp_from_address": "noreply@analytical.example", "smtp_from_name": "TX.WTF",
         "imap_host": "", "imap_port": 993, "imap_username": "", "imap_use_ssl": True}
EMAIL_BOOLS = ("email_enabled", "smtp_use_tls", "smtp_use_ssl", "imap_use_ssl")
EMAIL_INTS = ("smtp_port", "imap_port")

# Federation (GET /admin/federation/settings): off, no domain yet, peering by allowlist.
FEDERATION = {"enabled": False, "local_domain": "", "peering_policy": "allowlist",
              "key_id": "https://tx.example/actor#main-key",
              "key_fingerprint": "SHA256:3f2a9c0b7d4e1a6f", "public_key": "-----BEGIN PUBLIC KEY-----"}


# The traffic admin API (txwtf/api/traffic.py, txwtf/core/traffic.py on cy-pca/txwtf's
# feat/traffic-ta3): every series and what a point's value is, the labels /top ranks by, and the
# tiers a series is read at.
TRAFFIC_SERIES = {
    "requests": "count", "requests.geo": "count", "logins": "count", "refusals": "count",
    "ws.sessions": "count", "bytes.in": "sum", "bytes.out": "sum", "latency_ms": "mean",
    "clients": "count", "federation.activities": "count", "ws.messages": "count",
    "sessions.active": "gauge", "federation.peers.live": "gauge", "connections.live": "node_gauge",
}
TRAFFIC_TOP_BY = {
    "group": ("requests", "group"), "status_class": ("requests", "status_class"),
    "country": ("requests.geo", "country"), "region": ("requests.geo", "region"),
    "client": ("clients", "family"), "refusal_reason": ("refusals", "reason"),
    "login_method": ("logins", "method"),
}
# latency_ms's histogram edges (txwtf.core.traffic.HISTOGRAMS): a count per bucket, the last
# above 10 s.
LATENCY_EDGES = (5, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000)
TRAFFIC_TIERS = {"10s": 10, "1m": 60, "1h": 3600}

# The last complete minute, every node's together (TrafficLiveResponse).
TRAFFIC_LIVE = {
    "start": "2026-12-04T12:33:10+00:00", "end": "2026-12-04T12:34:10+00:00",
    "window_seconds": 60, "requests": 742, "requests_per_second": 742 / 60,
    "requests_by_status_class": {"2xx": 700, "3xx": 12, "4xx": 25, "5xx": 5},
    "latency_ms_avg": 18.4, "latency_ms_max": 412.0,
    "latency_ms_p50": 9.2, "latency_ms_p95": 85.0, "latency_ms_p99": 240.0,
    "bytes_in_per_second": 2150.0, "bytes_out_per_second": 48640.0,
    "logins": {"fail": 1, "ok": 3}, "refusals": {"auth": 1, "country": 2, "rate_limit": 5},
    "ws_sessions": {"accepted": 4, "refused": 1},
    "clients": {"bot": 40, "browser": 520, "nicotina": 150, "other": 2, "sdk": 30},
    "connections_live": 42.0, "connections_live_by_node": {"node-a": 20.0, "node-b": 22.0},
    "sessions_active": 17.0,
}

# Events an hour for /top: each label value's.
TRAFFIC_TOP = {
    "group": [("social", 1800), ("user", 640), ("static", 420), ("other", 90), ("ws", 50)],
    "status_class": [("2xx", 2800), ("3xx", 50), ("4xx", 130), ("5xx", 20)],
    "country": [("US", 1460), ("DE", 610), ("GB", 380), ("ZZ", 240), ("BR", 160), ("JP", 90),
                ("FR", 40), ("CA", 10), ("NL", 6), ("SE", 2), ("NO", 2)],
    # only requests whose region is known (txwtf's top leaves the rest out)
    "region": [("US-TX", 700), ("US-CA", 420), ("DE-BY", 330), ("GB-ENG", 280)],
    "client": [("browser", 2100), ("nicotina", 600), ("bot", 160), ("sdk", 120), ("other", 20)],
    "refusal_reason": [("rate_limit", 30), ("country", 12), ("auth", 6)],
    "login_method": [("password", 40), ("2fa", 22), ("oidc", 9), ("oauth", 3)],
}


def _traffic_time(value, name):
    """As txwtf's _parse_time: ISO 8601, Z or an offset; naive is UTC. None when absent."""
    if not value:
        return None
    try:
        when = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        raise ValueError(f"{name} is not an ISO 8601 time: {value}")
    return when if when.tzinfo else when.replace(tzinfo=timezone.utc)


def _traffic_points(name, kind, frm, to, step, want, keep):
    """A series' points over [frm, to) at step seconds, made up from k, how many steps a bucket
    is before `to`: the same figures for the same distance whatever the clock says."""
    first = datetime.fromtimestamp(int(frm.timestamp()) // step * step, timezone.utc)
    out = []
    t = first
    while t < to:
        k = int((to - t).total_seconds()) // step
        per = step / 60  # the figures below are a minute's
        if name == "requests":
            rows = [({"status_class": "2xx"}, int((600 + 20 * (k % 7)) * per)),
                    ({"status_class": "3xx"}, int(12 * per)),
                    ({"status_class": "4xx"}, int((20 + 5 * (k % 3)) * per)),
                    ({"status_class": "5xx"}, int(5 * per) if k % 10 == 3 else 0)]
        elif name == "connections.live":
            rows = [] if k in (5, 6) else [({"node": "node-a"}, 20.0 + k % 4),
                                           ({"node": "node-b"}, 22.0)]
        elif name == "sessions.active":
            rows = [({}, 17.0 + k % 3)]
        elif name == "federation.peers.live":
            rows = [({}, 3.0 + k % 2)]
        elif name == "latency_ms":
            # (labels, requests, their summed ms, fastest, slowest, the histogram's counts)
            n = int(700 * per)
            hist = [int(c * per) for c in (100, 180, 160, 120, 80, 40, 14, 4, 2, 0, 0, 0)]
            rows = [({"group": "social"}, n, n * (15.0 + k % 5), 1.0, 400.0 + k % 3, hist)]
        elif name in ("bytes.in", "bytes.out"):
            kb = 2 if name == "bytes.in" else 48 + k % 4
            rows = [({"proto": "http", "group": "social"}, int(kb * 1024 * 60 * per))]
        elif name == "logins":
            rows = [({"method": "password", "result": "ok"}, int(3 * per)),
                    ({"method": "password", "result": "fail"}, int(per) if k % 4 == 1 else 0)]
        elif name == "refusals":
            rows = [({"reason": "rate_limit"}, int(5 * per)),
                    ({"reason": "country"}, int(2 * per) if k % 3 == 0 else 0),
                    ({"reason": "auth"}, int(per))]
        elif name == "ws.sessions":
            rows = [({"result": "accepted", "tls": "yes"}, int(4 * per)),
                    ({"result": "refused", "tls": "yes"}, int(per) if k % 5 == 2 else 0)]
        elif name == "ws.messages":
            rows = [({"direction": "in", "kind": "ping"}, int(12 * per)),
                    ({"direction": "out", "kind": "pong"}, int(12 * per)),
                    ({"direction": "out", "kind": "event"}, int((30 + k % 6) * per))]
        elif name == "federation.activities":
            rows = [({"direction": "in", "result": "accepted", "peer": "peer.example"},
                     int(6 * per)),
                    ({"direction": "out", "result": "delivered", "peer": "peer.example"},
                     int((8 + k % 2) * per))]
        elif name == "clients":
            rows = [({"family": f}, int(c * per)) for f, c in
                    (("browser", 520), ("nicotina", 150), ("sdk", 30), ("bot", 40), ("other", 2))]
        else:
            rows = [({}, int(10 * per))]
        rows = [row for row in rows
                if row[1] and all(row[0].get(key) == val for key, val in want.items())]
        none = {"p50": None, "p95": None, "p99": None, "hist": None}
        if kind == "mean":  # latency_ms: count, sum, min, max, and the percentiles from hist
            groups = {}
            for lab, n, total, lo, hi, hist in rows:
                key = tuple((g, lab.get(g, "")) for g in keep)
                c, s, a, b, h = groups.get(key, (0, 0.0, lo, hi, [0] * len(hist)))
                groups[key] = (c + n, s + total, min(a, lo), max(b, hi),
                               [x + y for x, y in zip(h, hist)])
            for key, (c, s, lo, hi, hist) in sorted(groups.items()):
                out.append({"t": t.isoformat(), "labels": dict(key), "value": s / c, "count": c,
                            "sum": s, "min": lo, "max": hi, **_percentiles(hist, lo, hi),
                            "hist": hist})
        elif kind == "node_gauge":
            if rows:
                if "node" in keep:
                    out += [{"t": t.isoformat(), "labels": lab, "value": v, "count": None,
                             "sum": None, "min": None, "max": None, **none} for lab, v in rows]
                else:
                    out.append({"t": t.isoformat(), "labels": {}, "value": sum(v for _, v in rows),
                                "count": None, "sum": None, "min": None, "max": None, **none})
        else:
            groups = {}
            for lab, v in rows:
                key = tuple((g, lab.get(g, "")) for g in keep)
                groups[key] = groups.get(key, 0) + v
            for key, v in sorted(groups.items()):
                if kind == "count":
                    agg = {"count": v, "sum": float(v), "min": 1.0, "max": 1.0, "value": float(v)}
                elif kind == "sum":  # bytes: an event per request, value their sum
                    agg = {"count": int(60 * per), "sum": float(v), "min": 0.0, "max": float(v),
                           "value": float(v)}
                else:  # a gauge sampled six times a minute
                    n = max(1, int(6 * per))
                    agg = {"count": n, "sum": v * n, "min": v, "max": v, "value": v}
                out.append({"t": t.isoformat(), "labels": dict(key), **agg, **none})
        t += timedelta(seconds=step)
    return out


def _percentiles(hist, lo, hi):
    """p50, p95 and p99 from a histogram's counts over LATENCY_EDGES, interpolated within a bucket
    (the first from the fastest, the last to the slowest), as txwtf's reads give them."""
    total = sum(hist)
    out = {}
    for name, q in (("p50", 0.5), ("p95", 0.95), ("p99", 0.99)):
        if not total:
            out[name] = None
            continue
        rank, seen = q * total, 0
        for i, c in enumerate(hist):
            if c and seen + c >= rank:
                a = lo if i == 0 else LATENCY_EDGES[i - 1]
                b = hi if i == len(LATENCY_EDGES) else LATENCY_EDGES[i]
                out[name] = round(a + (b - a) * (rank - seen) / c, 1)
                break
            seen += c
    return out


def _unprocessable(loc, msg, value, kind="int_parsing"):
    """FastAPI's 422 detail: a list of what pydantic found wrong."""
    return {"detail": [{"type": kind, "loc": list(loc), "msg": msg, "input": value}]}


def _q(query, key, default=None):
    return query.get(key, [default])[0]


def _flag(query, key, default=False):
    v = _q(query, key)
    return default if v is None else v.lower() in ("1", "true", "yes")


class Admin:
    """The admin side of the stub's state. accounts: username -> the stub's USERS or AUTHORS
    entry (each has id, name and created_time or not); posts_of(username) counts their posts."""

    def __init__(self, accounts, avatar_of, posts_of, public_config=None):
        self.lock = threading.RLock()  # patch_profile runs inside _admin's hold too
        # stub_txwtf's PUBLIC_CONFIG: what /stats/public shows (PUT /admin/traffic/public sets
        # it), and refuse, a country the stub's country policy refuses
        self.public = public_config if public_config is not None else {}
        self.traffic_denied = set()
        self.traffic_fail = 0  # the next series reads that fail (stub_txwtf's /stub/traffic)
        self.policy = {"mode": "off", "countries": [], "admit_unknown": True,
                       "exempt_federation": True, "exempt_backchannel": True, "exempt_users": []}
        self.accounts = accounts
        self.own = set(accounts)  # the stub's own accounts; the students are this file's
        for n, a in STUDENTS.items():
            self.accounts.setdefault(n, dict(a))
        self.avatar_of = avatar_of
        self.posts_of = posts_of
        self.enabled = {n: True for n in accounts}
        self.admins = {n for n, a in accounts.items() if a.get("is_admin")}
        self.two_factor = {n for n, a in accounts.items() if a.get("login_2fa_email_enabled")}
        self.groups = [dict(g) for g in GROUPS]
        self.members = {g: dict(m) for g, m in MEMBERS.items()}
        self.next_group = 4
        self.grants = {g: [PERMISSIONS[n] for n in names] for g, names in GRANTS.items()}
        self.invites = [dict(c) for c in INVITES]
        self.next_invite = 4
        self.invite_only = False
        self.site = dict(SITE)
        self.email = dict(EMAIL)
        self.email_passwords = {"smtp_password": "", "imap_password": ""}
        self.federation = dict(FEDERATION)
        self.log = [{"id": 300 - i, "event_time": t, "username": u, "event_code": c,
                     "event_desc": d, "endpoint": e} for i, (t, u, c, d, e) in enumerate(LOG)]
        self.next_log = 301

    # --- what the rest of the stub asks ----------------------------------------------------

    def disabled(self, username):
        return not self.enabled.get(username, True)

    def is_admin(self, username):
        return username in self.admins

    def traffic_viewer(self, username):
        """StatsTrafficView: the admin group's and site_admin's (txwtf/core/codes.py), unless a
        test took it away (stub_txwtf's /stub/traffic deny)."""
        return (username in self.admins or username in SITE_ADMINS) and \
            username not in self.traffic_denied

    def invite_check(self, code):
        """(valid, why not) for a sign-up's invite code, as txwtf's validate_invite_code."""
        with self.lock:
            c = next((c for c in self.invites if c["code"] == code), None)
            if c is None:
                return False, "Invalid invite code"
            if not c["is_active"]:
                return False, "This invite code is no longer active"
            if c["max_uses"] and c["use_count"] >= c["max_uses"]:
                return False, "This invite code has reached its usage limit"
            return True, None

    def invite_use(self, code):
        with self.lock:
            for c in self.invites:
                if c["code"] == code:
                    c["use_count"] += 1

    def uses_code(self, username):
        """Whether the account signs in with the emailed second factor (an admin may turn it off)."""
        return username in self.two_factor

    def patch_profile(self, username, body):
        """A profile (UserProfileResponse) as an admin has left the account."""
        if username not in self.accounts:
            return body
        with self.lock:
            body["enabled"] = self.enabled[username]
            body["is_admin"] = username in self.admins
            body["login_2fa_email_enabled"] = username in self.two_factor
            body["groups"] = [{"group_id": g["id"], "group_name": g["name"],
                               "is_group_admin": self.members.get(g["id"], {}).get(username, False)}
                              for g in self.groups if username in self.members.get(g["id"], {})]
        return body

    def site_value(self, key):
        return self.site.get(key)

    # --- helpers ---------------------------------------------------------------------------

    def _id(self, username):
        return self.accounts[username]["id"]

    def _name_of(self, user_id):
        return next((n for n, a in self.accounts.items() if a["id"] == user_id), None)

    def _entry(self, user, code, desc, endpoint):
        # with self.lock held
        self.log.insert(0, {"id": self.next_log, "event_time": "2026-10-31T09:00:00",
                            "username": user, "event_code": code, "event_desc": desc,
                            "endpoint": endpoint})
        self.next_log += 1

    def _group(self, group_id):
        return next((g for g in self.groups if g["id"] == group_id), None)

    def _list_entry(self, n):
        a = self.accounts[n]
        return {
            "id": a["id"], "username": n,
            "email": a.get("email", n.split("@")[0] + "@example.org"),
            "name": a["name"], "avatar_file_id": None,
            "avatar_url": self.avatar_of(n) if n in self.own else None,
            "card_image_url": a.get("card_image_url"), "email_verified": True,
            "enabled": self.enabled[n], "created_time": a.get("created_time", "2025-01-01T00:00:00"),
            "last_login": a.get("last_login", "2026-10-30T11:59:00"),
            "last_activity": "2026-10-30T12:00:00",
            "status": a.get("status", "offline"), "is_admin": n in self.admins,
            "last_login_country": a.get("country", "US"), "post_count": self.posts_of(n),
            "view_count": a.get("view_count", 3), "engagement_score": str(a.get("engagement", 0)),
            "is_monetized": False,
        }

    # --- the routes ------------------------------------------------------------------------

    def handle(self, h, method, path, query, user):
        """Answer an admin route for signed-in user USER: (status,) when it is one, else None.
        h is the stub's request handler (its reply and json_body)."""
        route = (method, path.rstrip("/") or "/")
        known = {
            ("GET", "/user/list"), ("PUT", "/user/update"), ("PUT", "/group/user/sysadmin"),
            ("GET", "/group/all"), ("GET", "/group"), ("POST", "/group"), ("DELETE", "/group"),
            ("GET", "/group/members"), ("POST", "/group/user"), ("DELETE", "/group/user"),
            ("PUT", "/group/user/admin"), ("GET", "/invite/mode"), ("PUT", "/invite/mode"),
            ("GET", "/invite/codes"), ("POST", "/invite/codes"), ("GET", "/logs"),
            ("GET", "/group/perms"), ("POST", "/perms"), ("DELETE", "/perms"),
            ("GET", "/email/settings"), ("PUT", "/email/settings"),
        } | {("PUT", "/site/" + key) for key in SITE_FIELDS}
        traffic = {("GET", "/admin/traffic/live"), ("GET", "/admin/traffic/series"),
                   ("GET", "/admin/traffic/top")}
        federation = {("GET", "/admin/federation/settings"), ("PUT", "/admin/federation/settings")}
        settings = {("GET", "/admin/traffic/country-policy"),
                    ("PUT", "/admin/traffic/country-policy"),
                    ("GET", "/admin/traffic/public"), ("PUT", "/admin/traffic/public")}
        invite_one = path.startswith("/invite/codes/") and path.split("/")[3].isdigit()
        if route == ("GET", "/perms/codes"):  # public, as txwtf's
            return (h.reply(200, dict(PERMISSIONS)),)
        if route == ("GET", "/perms/user"):
            return (self._perms_user(h, query, user),)
        if (route in traffic or route in settings) and self.public.get("refuse"):
            # txwtf's country policy, before any route (txwtf/api/country_policy.py)
            country = self.public["refuse"]
            return (h.reply(403, {
                "detail": "This server does not accept connections from your country "
                          f"({country}).", "error": "CountryRefused", "country": country},
                {"Cache-Control": "no-store"}),)
        if route in traffic:
            if not self.traffic_viewer(user):  # StatsTrafficView
                return (h.reply(403, {"detail": ACCESS_DENIED}),)
            return (self._traffic(h, route[1], query),)
        if route in settings:
            if user not in self.admins:  # TrafficCountryPolicyGet ... : the admin group's
                return (h.reply(403, {"detail": ACCESS_DENIED}),)
            with self.lock:
                return (self._traffic_settings(h, method, route[1], user),)
        if route in federation:
            if user not in self.admins:  # FederationAdmin; its router maps AccessDenied to 403
                return (h.reply(403, {"detail": ACCESS_DENIED}),)
            with self.lock:
                return (self._federation(h, method, user),)
        if route not in known and not invite_one:
            return None
        if user not in self.admins:
            return (h.reply(401, {"detail": ACCESS_DENIED}),)
        with self.lock:
            return (self._admin(h, method, route[1], path, query, user),)

    def _traffic(self, h, route, query):
        """The traffic admin API, as txwtf/api/traffic.py answers it (its 400s too)."""
        if route == "/admin/traffic/live":
            return h.reply(200, dict(TRAFFIC_LIVE))
        if route == "/admin/traffic/series":
            with self.lock:
                failing, self.traffic_fail = self.traffic_fail > 0, max(0, self.traffic_fail - 1)
            if failing:
                return h.reply(500, {"detail": "Internal Server Error"})
            name = _q(query, "name")
            kind = TRAFFIC_SERIES.get(name)
            if kind is None:
                return h.reply(400, {"detail": f"Unknown series {name}; known: "
                                               f"{', '.join(sorted(TRAFFIC_SERIES))}"})
            try:
                to = _traffic_time(_q(query, "to"), "to") or datetime.now(timezone.utc)
                frm = _traffic_time(_q(query, "from"), "from") or to - timedelta(hours=1)
            except ValueError as e:
                return h.reply(400, {"detail": str(e)})
            if frm >= to:
                return h.reply(400, {"detail": "from must be before to"})
            step = _q(query, "step", "auto")
            if step == "auto":
                span = (to - frm).total_seconds()
                step = "10s" if span <= 2 * 3600 else "1m" if span <= 3 * 86400 else "1h"
            elif step not in TRAFFIC_TIERS:
                return h.reply(400, {"detail": "step must be 10s, 1m, 1h or auto"})
            if (to - frm).total_seconds() / TRAFFIC_TIERS[step] > 5000:
                return h.reply(400, {"detail": f"More than 5000 points at step {step}; "
                                               "use a coarser step"})
            want = {}
            for part in (_q(query, "labels") or "").split(","):
                if part:
                    key, sep, val = part.partition("=")
                    if not sep or not key.strip():
                        return h.reply(400, {"detail": "labels must be key=value pairs "
                                                       "separated by commas"})
                    want[key.strip()] = val.strip()
            keep = [g.strip() for g in (_q(query, "group_by") or "").split(",") if g.strip()]
            return h.reply(200, {
                "name": name, "kind": kind, "step": step, "start": frm.isoformat(),
                "end": to.isoformat(),
                "points": _traffic_points(name, kind, frm, to, TRAFFIC_TIERS[step], want, keep)})
        by = _q(query, "by")
        if by not in TRAFFIC_TOP_BY:
            return h.reply(400, {"detail": f"by must be one of {', '.join(TRAFFIC_TOP_BY)}"})
        bounds = {"hours": (24, 1095 * 24), "limit": (10, 100)}
        got = {}
        for key, (default, most) in bounds.items():
            raw = _q(query, key, str(default))
            try:
                got[key] = int(raw)
            except ValueError:
                return h.reply(422, _unprocessable(
                    ("query", key), "Input should be a valid integer, unable to parse string "
                    "as an integer", raw))
            if not 1 <= got[key] <= most:
                bad = ("greater_than_equal", "Input should be greater than or equal to 1") \
                    if got[key] < 1 else ("less_than_equal",
                                          f"Input should be less than or equal to {most}")
                return h.reply(422, _unprocessable(("query", key), bad[1], raw, bad[0]))
        hours, limit = got["hours"], got["limit"]
        counts = [(v, c * hours) for v, c in TRAFFIC_TOP[by]]
        total = sum(c for _, c in counts)
        to = datetime.now(timezone.utc)
        return h.reply(200, {
            "by": by, "hours": hours, "start": (to - timedelta(hours=hours)).isoformat(),
            "end": to.isoformat(), "total": total,
            "entries": [{"value": v, "count": c, "share": c / total if total else 0.0}
                        for v, c in sorted(counts, key=lambda vc: (-vc[1], vc[0]))[:limit]]})

    def _perms_user(self, h, query, user):
        """GET /perms/user?user_id=: an account's codes, from its groups (and site_admin's)."""
        raw = _q(query, "user_id")
        try:
            uid = int(raw)
        except (TypeError, ValueError):
            return h.reply(422, _unprocessable(("query", "user_id"), "Input should be a valid "
                                               "integer, unable to parse string as an integer",
                                               raw))
        who = self._name_of(uid)
        if who is None:
            return h.reply(400, {"detail": f"No user {uid} (UserDoesNotExist)"})
        if who != user and user not in self.admins:  # UserReadPermissions
            return h.reply(401, {"detail": ACCESS_DENIED})
        with self.lock:
            codes = {PERMISSIONS["UserReadPermissionsSelf"]}
            for gid, members in self.members.items():
                if who in members:
                    codes.update(self.grants.get(gid, []))
            if who in self.admins:
                codes.update(PERMISSIONS[n] for n in (
                    "StatsTrafficView", "TrafficCountryPolicyGet", "TrafficCountryPolicySet",
                    "TrafficPublicStatsGet", "TrafficPublicStatsSet"))
            if who in SITE_ADMINS:
                codes.update(PERMISSIONS[n] for n in SITE_ADMIN_GRANTS)
        return h.reply(200, sorted(codes))

    def _traffic_settings(self, h, method, route, user):
        """The country policy and the public figures' settings, as txwtf's routers answer them:
        the whole of it back, a 400 for a value it refuses, FastAPI's 422 for a wrong type.
        txwtf logs a change to its logger, not the system log, so neither is an entry here."""
        body = h.json_body() if method == "PUT" else None
        if method == "PUT" and not isinstance(body, dict):
            return h.reply(422, _unprocessable(("body",), "Input should be a valid dictionary",
                                               body, "dict_type"))
        if route == "/admin/traffic/country-policy":
            if method == "PUT":
                for key in ("admit_unknown", "exempt_federation", "exempt_backchannel"):
                    if key in body and not isinstance(body[key], bool):
                        return h.reply(422, _unprocessable(
                            ("body", key), "Input should be a valid boolean", body[key],
                            "bool_type"))
                mode = body.get("mode", "off")
                if mode not in ("off", "deny", "allow"):
                    return h.reply(400, {"detail": f"mode must be off, deny or allow, not {mode}"})
                countries = [str(c).strip().upper() for c in body.get("countries") or []]
                bad = [c for c in countries if len(c) != 2 or not c.isalpha()]
                if bad:
                    return h.reply(400, {"detail": "not ISO 3166-1 alpha-2 country codes: "
                                                   + ", ".join(bad)})
                users = [str(u).strip() for u in body.get("exempt_users") or []]
                unknown = [u for u in users if u not in self.accounts]
                if unknown:
                    return h.reply(400, {"detail": "no such user: " + ", ".join(unknown)})
                self.policy = {"mode": mode, "countries": sorted(set(countries)),
                               "admit_unknown": body.get("admit_unknown", True),
                               "exempt_federation": body.get("exempt_federation", True),
                               "exempt_backchannel": body.get("exempt_backchannel", True),
                               "exempt_users": users}
            return h.reply(200, {**self.policy, "geoip_available": True})
        if method == "PUT":
            for key in ("min_clients", "max_countries"):
                if key in body and (isinstance(body[key], bool) or not isinstance(body[key], int)):
                    return h.reply(422, _unprocessable(
                        ("body", key), "Input should be a valid integer, unable to parse string "
                        "as an integer", body[key]))
            hidden = list(body.get("hidden_sections") or [])
            unknown = [s for s in hidden if s not in ("rates", "live", "countries", "daily")]
            if unknown:
                return h.reply(400, {"detail": "unknown section(s): " + ", ".join(unknown)
                                               + "; known: rates, live, countries, daily"})
            mc, mx = body.get("min_clients", 10), body.get("max_countries", 10)
            if not 2 <= mc <= 1000:
                return h.reply(400, {"detail": "min_clients must be between 2 and 1000"})
            if not 1 <= mx <= 50:
                return h.reply(400, {"detail": "max_countries must be between 1 and 50"})
            self.public.update({"enabled": bool(body.get("enabled", True)),
                                "hidden_sections": hidden, "min_clients": mc,
                                "max_countries": mx})
        return h.reply(200, {
            "enabled": self.public.get("enabled", True),
            "hidden_sections": list(self.public.get("hidden_sections") or []),
            "min_clients": self.public.get("min_clients", 10),
            "max_countries": self.public.get("max_countries", 10),
            "sections": ["rates", "live", "countries", "daily"], "distinct_clients": "local"})

    def _federation(self, h, method, user):
        """GET/PUT /admin/federation/settings, as txwtf's admin_federation router: the policy
        checked (a 400), a domain lowercased."""
        if method == "PUT":
            body = h.json_body()
            if not isinstance(body, dict):
                return h.reply(422, _unprocessable(("body",), "Input should be a valid dictionary",
                                                   body, "dict_type"))
            if "enabled" in body and not isinstance(body["enabled"], bool):
                return h.reply(422, _unprocessable(("body", "enabled"),
                                                   "Input should be a valid boolean",
                                                   body["enabled"], "bool_type"))
            policy = body.get("peering_policy")
            if policy is not None and policy not in ("open", "allowlist", "closed"):
                return h.reply(400, {"detail": "peering_policy must be open, allowlist or closed "
                                               "(InvalidInput)"})
            if body.get("enabled") is True and not (body.get("local_domain")
                                                    or self.federation["local_domain"]):
                return h.reply(400, {"detail": "Set the local domain before turning federation "
                                               "on (FederationLocalDomainUnset)"})
            for k in ("enabled", "peering_policy"):
                if body.get(k) is not None:
                    self.federation[k] = body[k]
            if body.get("local_domain") is not None:
                self.federation["local_domain"] = str(body["local_domain"]).strip().lower()
        return h.reply(200, dict(self.federation))

    def _admin(self, h, method, route, path, query, user):
        invite_one = path.startswith("/invite/codes/") and path.split("/")[3].isdigit()
        if route == "/user/list":
            entries = [self._list_entry(n) for n in self.accounts]
            for field in ("username", "name", "email"):  # ILIKE %x%
                want = (_q(query, field) or "").lower()
                if want:
                    entries = [e for e in entries if want in (e[field] or "").lower()]
            domain = (_q(query, "email_domain") or "").lower()
            if domain:  # ILIKE %@domain
                entries = [e for e in entries if (e["email"] or "").lower().endswith("@" + domain)]
            gid = _q(query, "group_id")
            if gid:
                try:
                    members = self.members.get(int(gid), {})
                except ValueError:
                    return h.reply(422, _unprocessable(("query", "group_id"), "Input should be a "
                                                       "valid integer, unable to parse string as "
                                                       "an integer", gid))
                entries = [e for e in entries if e["username"] in members]
            order = _q(query, "order_by", "id")
            if order not in ("id", "username", "name", "email", "created_time", "last_login",
                             "last_activity", "engagement_score"):
                order = "id"  # as txwtf: an order it doesn't know is by id
            entries.sort(key=lambda e: (e[order] if order != "engagement_score"
                                        else float(e[order]), e["id"]),
                         reverse=_flag(query, "order_desc"))
            names = [e["username"] for e in entries]
            limit = max(1, min(int(_q(query, "limit", "50")), 200))
            offset = int(_q(query, "offset", "0"))
            return h.reply(200, {"users": [self._list_entry(n) for n in names[offset:offset + limit]],
                                 "total_count": len(names), "limit": limit, "offset": offset})
        if route in ("/user/update", "/group/user/sysadmin"):
            body = h.json_body() or {}
            n = self._name_of(body.get("user_id"))
            if n is None:
                return h.reply(404, {"detail": "User not found"})
            # As txwtf's models take them: is_admin is a required bool (null is a 422); enabled
            # and login_2fa_email_enabled are Optional, so null leaves them as they are.
            if route == "/group/user/sysadmin":
                if not isinstance(body.get("is_admin"), bool):
                    return h.reply(422, {"detail": "is_admin: a boolean"})
                (self.admins.add if body["is_admin"] else self.admins.discard)(n)
                self._entry(user, USER_UPDATE, f"{n} is_admin={body['is_admin']}", path)
            else:
                if isinstance(body.get("enabled"), bool):
                    self.enabled[n] = body["enabled"]
                    self._entry(user, USER_UPDATE, f"{n} enabled={self.enabled[n]}", path)
                if body.get("login_2fa_email_enabled") is False:
                    self.two_factor.discard(n)
                    self._entry(user, USER_UPDATE, f"{n} login_2fa_email_enabled=false", path)
            return h.reply(200, h.profile_of(n))
        if route == "/group/all":
            return h.reply(200, [dict(g, metadata_id=None) for g in self.groups])
        if route == "/group" and method == "GET":
            g = self._group(int(_q(query, "group_id", "0")))
            return h.reply(200, dict(g, metadata_id=None)) if g else \
                h.reply(400, {"detail": "Group not found (GroupDoesNotExist)"})
        if route == "/group" and method == "POST":
            body = h.json_body() or {}
            name = (body.get("group_name") or "").strip()
            if not name:
                return h.reply(422, {"detail": "group_name: required"})
            if any(g["name"] == name for g in self.groups):
                return h.reply(400, {"detail": f"Group {name} already exists (GroupExists)"})
            g = {"id": self.next_group, "name": name, "desc": body.get("description"),
                 "creator_user_id": self._id(user)}
            self.next_group += 1
            self.groups.append(g)
            self.members[g["id"]] = {}
            self._entry(user, GROUP_CREATE, f"{name} created", path)
            return h.reply(200, dict(g, metadata_id=None))
        if route == "/group" and method == "DELETE":
            name = _q(query, "group_name", "")
            g = next((g for g in self.groups if g["name"] == name), None)
            if g is None:
                return h.reply(400, {"detail": f"Group {name} does not exist (GroupDoesNotExist)"})
            self.groups.remove(g)
            self.members.pop(g["id"], None)
            self._entry(user, GROUP_DELETE, f"{name} deleted", path)
            return h.reply(200, None)
        if route == "/group/members":
            g = self._group(int(_q(query, "group_id", "0")))
            if g is None:
                return h.reply(400, {"detail": "Group not found (GroupDoesNotExist)"})
            members = sorted(self.members[g["id"]].items(), key=lambda kv: self._id(kv[0]))
            return h.reply(200, [{"user_id": self._id(n), "username": n,
                                  "name": self.accounts[n]["name"],
                                  "email": self.accounts[n].get("email", ""),
                                  "avatar_url": self.avatar_of(n), "is_group_admin": a}
                                 for n, a in members])
        if route == "/group/perms":
            g = self._group(int(_q(query, "group_id", "0")))
            if g is None:
                return h.reply(400, {"detail": "Group not found (GroupDoesNotExist)"})
            return h.reply(200, list(self.grants.get(g["id"], [])))
        if route == "/perms" and method == "POST":
            body = h.json_body() or {}
            g = self._group(body.get("group_id"))
            codes = body.get("permission_codes")
            if g is None or not isinstance(codes, list) or \
                    not all(c in PERMISSIONS.values() for c in codes):
                return h.reply(422, {"detail": "group_id and permission_codes: valid ones"})
            have = self.grants.setdefault(g["id"], [])
            made = []
            for c in codes:
                if c in have:
                    return h.reply(400, {"detail": f"Group {g['name']} has it (GroupHasPermission)"})
                have.append(c)
                made.append({"id": 5000 + c, "metadata_id": None, "group_id": g["id"],
                             "permission": c})
                self._entry(user, GROUP_ADD_PERMISSION, f"{g['name']} granted {c}", "/perms/")
            return h.reply(200, made)
        if route == "/perms" and method == "DELETE":
            g = self._group(int(_q(query, "group_id", "0")))
            n = int(h.headers.get("Content-Length") or 0)
            try:
                codes = json.loads(h.rfile.read(n) or b"null")
            except ValueError:
                codes = None
            if g is None or not isinstance(codes, list):
                return h.reply(422, {"detail": "group_id and a list of codes"})
            have = self.grants.setdefault(g["id"], [])
            for c in codes:
                if c in have:
                    have.remove(c)
                    self._entry(user, GROUP_REMOVE_PERMISSION, f"{g['name']} lost {c}", "/perms/")
            return h.reply(200, None)
        if route in ("/group/user", "/group/user/admin"):
            body = h.json_body() or {}
            g = self._group(body.get("group_id"))
            n = self._name_of(body.get("user_id"))
            if g is None or n is None:
                return h.reply(400, {"detail": "No such group or user (GroupDoesNotExist)"})
            members = self.members[g["id"]]
            # is_group_admin: a bool, false when left out (GroupAssociationReq); null is a 422
            if "is_group_admin" in body and not isinstance(body["is_group_admin"], bool):
                return h.reply(422, {"detail": "is_group_admin: a boolean"})
            if method == "POST":
                if n in members:
                    return h.reply(400, {"detail": f"{n} is already in {g['name']} (GroupHasUser)"})
                members[n] = bool(body.get("is_group_admin"))
                self._entry(user, GROUP_ADD_USER, f"{n} added to {g['name']}", path)
            elif method == "DELETE":
                if n not in members:
                    return h.reply(400, {"detail": f"{n} is not in {g['name']} (GroupMissingUser)"})
                del members[n]
                self._entry(user, GROUP_REMOVE_USER, f"{n} removed from {g['name']}", path)
                return h.reply(200, None)
            else:
                if n not in members:
                    return h.reply(400, {"detail": f"{n} is not in {g['name']} (GroupMissingUser)"})
                members[n] = bool(body.get("is_group_admin"))
            return h.reply(200, {"id": 1000 + g["id"] * 10 + self._id(n), "metadata_id": None,
                                 "group_id": g["id"], "user_id": self._id(n),
                                 "is_group_admin": members[n]})
        if route == "/invite/mode":
            if method == "PUT":
                want = (h.json_body() or {}).get("invite_only")
                if not isinstance(want, bool):  # InviteOnlyModeRequest: a required bool
                    return h.reply(422, {"detail": "invite_only: a boolean"})
                self.invite_only = want
                self._entry(user, SETTING_CHANGE, f"invite_only={self.invite_only}", path)
            return h.reply(200, {"invite_only": self.invite_only})
        if route == "/invite/codes" and method == "GET":
            codes = [c for c in self.invites if c["creator_user_id"] == self._id(user)
                     and (c["is_active"] or _flag(query, "include_inactive"))]
            limit = min(int(_q(query, "limit", "50")), 100)
            offset = int(_q(query, "offset", "0"))
            return h.reply(200, {"codes": codes[offset:offset + limit], "total_count": len(codes),
                                 "limit": limit, "offset": offset})
        if route == "/invite/codes" and method == "POST":
            body = h.json_body() or {}
            uses = body.get("max_uses")
            if uses is not None and (not isinstance(uses, int) or uses < 1):
                return h.reply(422, {"detail": "max_uses: at least 1"})
            c = {"id": self.next_invite, "code": f"NEW-{self.next_invite:04d}",
                 "creator_user_id": self._id(user), "max_uses": uses, "use_count": 0,
                 "is_active": True, "created_at": "2026-10-31T09:00:00", "expires_at": None,
                 "note": body.get("note")}
            self.next_invite += 1
            self.invites.insert(0, c)
            return h.reply(200, c)
        if invite_one:
            parts = path.split("/")  # ['', 'invite', 'codes', ID, ...]
            c = next((c for c in self.invites if c["id"] == int(parts[3])), None)
            if c is None:
                return h.reply(404, {"detail": "Invite code not found"})
            rest = "/".join(parts[4:])
            if method == "DELETE" and rest == "":
                c["is_active"] = False
            elif method == "POST" and rest == "reactivate":
                c["is_active"] = True
            elif not (method == "GET" and rest == ""):
                return h.reply(404, {"detail": "Not Found"})
            return h.reply(200, c)
        if route == "/logs":
            entries = self.log if _flag(query, "order_desc", True) else list(reversed(self.log))
            code = _q(query, "event_code")
            if code:
                entries = [e for e in entries if e["event_code"] == int(code)]
            uid = _q(query, "user_id")
            if uid:
                entries = [e for e in entries if e["username"] and self._id(e["username"]) == int(uid)]
            limit = max(1, min(int(_q(query, "limit", "50")), 1000))
            offset = int(_q(query, "offset", "0"))
            page = [dict(e, user_id=self._id(e["username"]) if e["username"] else None,
                         auth_user_id=None, referrer=None, user_agent="stub",
                         remote_addr="10.0.0.2" if e["username"] else None)
                    for e in entries[offset:offset + limit]]
            return h.reply(200, {"entries": page, "total_count": len(entries), "limit": limit,
                                 "offset": offset})
        if route.startswith("/site/") and method == "PUT":
            key = route[len("/site/"):]
            field, kind = SITE_FIELDS[key]
            value = (h.json_body() or {}).get(field)
            if kind is int and isinstance(value, bool):
                value = int(value)  # pydantic's lax mode takes true for 1
            if not isinstance(value, kind):
                return h.reply(422, _unprocessable(
                    ("body", field), "Input should be a valid " +
                    ("string" if kind is str else "integer"), value,
                    "string_type" if kind is str else "int_type"))
            self.site[key] = value
            self._entry(user, SETTING_CHANGE, f"site {key} changed", path)
            return h.reply(200, {"message": f"{key} updated", "code": 0, "data": None})
        if route == "/email/settings":
            if method == "PUT":
                body = h.json_body()
                if not isinstance(body, dict):
                    return h.reply(422, _unprocessable(("body",), "Input should be a valid "
                                                       "dictionary", body, "dict_type"))
                for k, v in body.items():
                    want = bool if k in EMAIL_BOOLS else int if k in EMAIL_INTS else str
                    if v is None:
                        continue  # Optional: left as it is
                    if not isinstance(v, want) or (want is int and isinstance(v, bool)):
                        return h.reply(422, _unprocessable(
                            ("body", k), f"Input should be a valid {want.__name__}", v))
                    if k in self.email_passwords:
                        self.email_passwords[k] = v
                    elif k in self.email:
                        self.email[k] = v
                self._entry(user, SETTING_CHANGE, "email settings changed", path)
            return h.reply(200, {**self.email,
                                 "smtp_configured": bool(self.email["smtp_host"]),
                                 "imap_configured": bool(self.email["imap_host"])})
        return h.reply(404, {"detail": "Not Found"})
