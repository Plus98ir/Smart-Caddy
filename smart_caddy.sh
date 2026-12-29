#!/usr/bin/env bash
# =============================================================================
#  smart_caddy.sh - smart reverse proxy management for Caddy
#
#  Give it a domain, it writes the config, gets the certificate, validates
#  and reloads. If anything is wrong it rolls back - Caddy never goes down.
#
#  https://github.com/<you>/smart-caddy
#  License: MIT
#
#  Install:
#      curl -fsSL https://raw.githubusercontent.com/<you>/smart-caddy/main/smart_caddy.sh -o smart_caddy.sh
#      chmod +x smart_caddy.sh && sudo ./smart_caddy.sh install
#
#  Usage:
#      smart-caddy add panel.example.com 54321
#      smart-caddy add modem.example.com 2222 --host-header 127.0.0.1
#      smart-caddy del panel.example.com
#      smart-caddy doctor
# =============================================================================
set -euo pipefail

VERSION="1.8.8"
SELF_NAME="smart-caddy"

# --- changes (newest first; the panel shows the last two) ---
# v1.8.8 | 2026-12-29
#  en: Real visitor IP behind Fastly CDN: add official Fastly edge IP ranges to Caddy trusted_proxies and read Fastly-Client-IP alongside CF-Connecting-IP, preventing Fastly edge IPs from flooding x-ui IP logs.
#  fa: تشخیص IP واقعی کاربر پشت CDN فستلی (Fastly): اضافه شدن رنج‌های رسمی Fastly به trusted_proxies در Caddy و خواندن هدر Fastly-Client-IP در کنار CF-Connecting-IP تا IPهای لبه Fastly در لاگ IP پنل x-ui پر نشوند.
# v1.8.7 | 2026-12-29
#  en: Fix panel hanging on "Working..." when putting/taking an inbound on :443 (Direct on 443 / Reality tab) or running repair behind DNSGuard: defer DNSGuard restart by 1s so the HTTP response finishes cleanly, and wrap all Direct/Reality actions in resilient try/catch/finally recovery.
#  fa: رفع کامل باگ گیر کردن روی «در حال انجام…» هنگام قرار دادن یا برداشتن کانفیگ روی پورت 443 (Direct on 443 / تب Reality) و تعمیر پشت DNSGuard: ریستارت DNSGuard با ۱ ثانیه تأخیر انجام می‌شود و تمام دکمه‌های پنل در برابر قطعی لحظه‌ای محافظت شدند.
# v1.8.6 | 2026-12-29
#  en: Allow existing static directories (e.g. /var/www/...) as main backend in CLI/panel even when Admin panel option is ticked (for cover sites with panel/sub routes).
#  fa: اجازه دادن به پوشه‌های واقعی سایت استاتیک (مثل /var/www/...) در بک‌اند CLI و پنل حتی وقتی تیک Admin panel روشن است (مناسب سایت پوششی کنار مسیرهای پنل و ساب).
# v1.8.5 | 2026-12-29
#  en: Fix static directory backends (such as /var/www/...) being rejected or moved into Panel base path when editing sites that also have panel/subscription routes.
#  fa: رفع باگ پذیرفته‌نشدن مسیر پوشه سایت استاتیک (مثل /var/www/...) به عنوان مقصد اصلی هنگام ویرایش سایت‌هایی که مسیر پنل یا سابسکریپشن دارند.
# v1.8.4 | 2026-12-29
#  en: Fix panel hanging on "Working..." when adding/editing a site behind DNSGuard: defer the DNSGuard restart by 1s so the HTTP response reaches the browser cleanly, and handle transient network drops gracefully in the Save form.
#  fa: رفع باگ گیر کردن پنل روی «در حال انجام…» هنگام افزودن/ویرایش سایت پشت DNSGuard: ریستارت DNSGuard با ۱ ثانیه تأخیر انجام می‌شود تا پاسخ به مرورگر برسد و در صورت قطعی لحظه‌ای شبکه نیز فرم به‌جای گیر کردن، خودکار وضعیت را رفرش می‌کند.
# v1.8.3 | 2026-12-29
#  en: Sites list: sort sites (Custom drag order, Active first, Domain A-Z/Z-A, Name, Cert expiry) and drag-and-drop rows to reorder, saved persistently on the server.
#  fa: فهرست سایت‌ها: مرتب‌سازی (ترتیب دلخواه با درگ، فعال‌ها بالا، دامنه، نام، انقضای گواهی) و جابه‌جایی ردیف‌ها با Drag & Drop با ذخیره دائمی روی سرور.
#  en: Internal Route Path Rewrite: each route now has an optional Rewrite path (Caddy uri replace) so old paths (such as old subscription links) can transparently serve a new internal path without leaking the new path/domain via redirect; routes using redirect: also display a security warning.
#  fa: بازنویسی داخلی مسیر (Rewrite): هر مسیر حالا فیلد اختیاری Rewrite دارد (uri replace در Caddy) تا مسیرهای قدیمی (مثل لینک ساب قبلی) بدون Redirect و بدون لو رفتن دامنه/مسیر جدید، داخل سرور به مسیر جدید هدایت شوند؛ همچنین در صورت استفاده از redirect: روی مسیر، هشدار امنیتی نمایش داده می‌شود.
# v1.8.2 | 2026-12-22
#  en: Enable / disable sites and individual paths: pause any domain or route with one click (without deleting its config), with clear red Disabled badges, a Disabled filter chip, and preserved state across form saves.
#  fa: فعال و غیرفعال کردن سایت‌ها و مسیرها: هر دامنه یا مسیر را با یک کلیک موقتاً غیرفعال کن (بدون پاک شدن تنظیمات)، با نشانگر قرمز «غیرفعال»، فیلتر غیرفعال‌ها و حفظ وضعیت پس از ذخیره فرم.
#  en: Sites list: display the site's Name on top in bold with the domain underneath, making named services easier to scan at a glance.
#  fa: فهرست سایت‌ها: نام سایت به صورت پررنگ در بالا و دامنه زیر آن نمایش داده می‌شود تا پیدا کردن سرویس‌ها سریع‌تر شود.
#  en: Front proxy installed after Smart-Caddy (DNSGuard, Xray, Nginx, HAProxy, etc.): doctor detects when another program owns :443 while Caddy is still on direct ports, and repair automatically moves Caddy to loopback (127.0.0.1:8444/8081 + PROXY protocol), rebinds all sites, and registers them in DNSGuard when present.
#  fa: نصب پروکسی جلوی Smart-Caddy (مثل DNSGuard، Xray، Nginx، HAProxy و...): دستور doctor حالا وقتی برنامهٔ دیگری پورت 443 را گرفته باشد تشخیص می‌دهد و repair به صورت خودکار Caddy را روی loopback می‌برد، همه سایت‌ها را به 127.0.0.1 متصل می‌کند و در صورت وجود DNSGuard دامنه‌ها را هم در SNI_LOCAL_NAMES ثبت می‌کند.
#  en: Restore missing sites.d import automatically: if another tool (such as DNSGuard) overwrites Caddyfile and drops 'import /etc/caddy/sites.d/*.caddy', doctor reports it and apply/repair/panel restore it automatically.
#  fa: بازیابی خودکار خط import sites.d: اگر برنامهٔ دیگری (مثل DNSGuard) فایل Caddyfile را بازنویسی و خط import را پاک کرده باشد، doctor گزارش می‌دهد و apply/repair/panel آن را خودکار برمی‌گردانند.
# v1.8.1 | 2026-12-22
#  en: Sites list: each site and its paths/routes have an Openable tick and an optional name (both in the drawer and in the form) - named items show only their name (hover for the full path), and openable ones are tinted with your accent colour and grouped first.
#  fa: فهرست سایت‌ها: هر سایت و مسیرهایش تیک «قابل باز شدن» و نام اختیاری دارند (هم در کشوی سایت و هم در فرم) - مسیرهای نام‌دار فقط نامشان را نشان می‌دهند (با نگه داشتن موس مسیر کامل دیده می‌شود) و مسیرهای قابل باز شدن با رنگ تم در ابتدا مرتب می‌شوند.
#  en: Update card: new changes are now also shown before and after an update when a newer build of the same version is published.
#  fa: کارت به‌روزرسانی: از این به بعد حتی وقتی بیلد جدیدی از همان نسخه منتشر شود، تغییرات تازه قبل و بعد از آپدیت نمایش داده می‌شوند.
# v1.8.0 | 2026-12-05
#  en: A new look for the panel: a light and a dark theme (Auto follows your system), the side menu open with names, and quieter colours.
#  fa: ظاهر تازهٔ پنل: تم روشن و تیره (حالت «خودکار» از سیستم تو پیروی می‌کند)، منوی کنار باز با اسم‌ها، و رنگ‌های آرام‌تر.
#  en: Sites: one clear table with search and filters (warnings, CDN, panels). Click a site and it opens in a side drawer with the Save button always in view.
#  fa: سایت‌ها: یک جدول خوانا با جست‌وجو و فیلتر (هشدار، CDN، پنل). با کلیک روی هر سایت، کشویی از کنار باز می‌شود و دکمهٔ ذخیره همیشه دیده می‌شود.
#  en: Adding a site goes in three steps (site type, domain and backend, certificate), with a strip that shows what a browser will get.
#  fa: افزودن سایت در سه قدم (نوع سایت، دامنه و مقصد، گواهی)، با یک نوار که نشان می‌دهد مرورگر چه چیزی می‌بیند.
#  en: Cloudflare token check: when Cloudflare stops accepting the saved token, the dashboard, Settings, the Sites list and doctor say so - before certificates stop renewing.
#  fa: بررسی توکن کلودفلر: اگر کلودفلر توکن ذخیره‌شده را دیگر قبول نکند، داشبورد، تنظیمات، فهرست سایت‌ها و doctor خبر می‌دهند - قبل از اینکه تمدید گواهی‌ها متوقف شود.
#  en: Hand-made sites keep everything when saved from the form: other names (www...), no compression, and other blocks of the file (for example an own http:// block for a check file).
#  fa: سایت‌هایی که دستی نوشته شده‌اند با ذخیره از فرم چیزی از دست نمی‌دهند: اسم‌های دیگر (www و...)، بدون فشرده‌سازی، و بلوک‌های دیگر فایل (مثلاً بلوک http:// خود سایت برای یک فایل بررسی).
#  en: A route to a Reality inbound explains why it cannot work, and when that inbound already reaches clients on 443 it offers to delete the unused route.
#  fa: مسیری که به یک اینباند Reality می‌رود توضیح می‌دهد چرا کار نمی‌کند، و اگر آن اینباند همین الان روی 443 به کلاینت‌ها می‌رسد، پاک کردن مسیر بی‌استفاده را پیشنهاد می‌دهد.
# v1.7.3 | 2026-12-04
#  en: Sites list: a route that goes to an x-ui inbound shows which inbound it is, and warns when the two cannot connect - for example a TLS inbound behind a plain backend, https:// to an inbound without TLS, a path that does not match, or Reality behind Caddy - with how to fix it.
#  fa: فهرست سایت‌ها: مسیری که به یک اینباند x-ui می‌رود نشان می‌دهد کدام اینباند است و اگر این دو به هم وصل نشوند هشدار می‌دهد - مثلاً اینباند TLS پشت بک‌اند ساده، https:// به اینباند بدون TLS، مسیری که با اینباند یکی نیست، یا Reality پشت Caddy - همراه با راه درست کردنش.
# v1.7.2 | 2026-11-23
#  en: What's new: the Update card shows what the last two versions changed, and what a new version brings before you install it. Right after an update a short note shows it once.
#  fa: تازه‌ها: کارت به‌روزرسانی تغییرات دو نسخهٔ آخر را نشان می‌دهد و قبل از نصب می‌گوید نسخهٔ جدید چه چیزی دارد. بعد از هر به‌روزرسانی هم یک بار یک پیام کوتاه آن را نشان می‌دهد.
#  en: The panel shows the right version number (it kept saying 1.7.0).
#  fa: پنل شمارهٔ نسخه را درست نشان می‌دهد (قبلاً همیشه 1.7.0 می‌گفت).
# v1.7.1 | 2026-11-22
#  en: Reality on port 443 and 'Add module' (Cloudflare) work again on new servers: caddyserver.com no longer builds Caddy for everyone, so Smart-Caddy now brings its own Caddy build with these modules.
#  fa: Reality روی پورت 443 و دکمهٔ «Add module» (کلودفلر) روی سرورهای جدید دوباره کار می‌کنند: سایت caddyserver.com دیگر برای همه Caddy نمی‌سازد، پس Smart-Caddy حالا Caddy آمادهٔ خودش را با این ماژول‌ها می‌آورد.
#  en: The old Caddy is kept and comes back by itself if anything goes wrong.
#  fa: Caddy قبلی نگه داشته می‌شود و اگر مشکلی پیش بیاید خودش برمی‌گردد.
# --- end of changes ---
CONF_FILE="/etc/smart-caddy.conf"

# --- defaults (overridden by install / /etc/smart-caddy.conf) ----------------
CADDYFILE="/etc/caddy/Caddyfile"
SITES_DIR="/etc/caddy/sites.d"
CADDY_USER="caddy"
CADDY_GROUP="caddy"
CADDY_DATA="/var/lib/caddy/.local/share/caddy"
LE_LIVE="/etc/letsencrypt/live"
ACME_HOST="acme-v02.api.letsencrypt.org-directory"
FRONT_IP=""          # empty = do not emit bind (single-IP server)
ACME_EMAIL=""
SRC_DIR=""           # where install was run from, so 'panel' can find ui.py later

# Where to fetch a fresh copy of this script. Override with SMART_CADDY_URL.
SELF_URL="${SMART_CADDY_URL:-https://github.com/Plus98ir/Smart-Caddy/releases/latest/download/smart_caddy.sh}"

[[ -r "$CONF_FILE" ]] && . "$CONF_FILE"

# --- output ------------------------------------------------------------------
if [[ -t 1 ]]; then
	C_OK=$'\e[32m'; C_ERR=$'\e[31m'; C_WARN=$'\e[33m'
	C_INF=$'\e[36m'; C_DIM=$'\e[2m'; C_B=$'\e[1m'; C_OFF=$'\e[0m'
else
	C_OK=""; C_ERR=""; C_WARN=""; C_INF=""; C_DIM=""; C_B=""; C_OFF=""
fi
ok()   { printf '%s[ ok ]%s %s\n'   "$C_OK"   "$C_OFF" "$*"; }
info() { printf '%s[info]%s %s\n'   "$C_INF"  "$C_OFF" "$*"; }
warn() { printf '%s[warn]%s %s\n'   "$C_WARN" "$C_OFF" "$*"; }
dim()  { printf '%s       %s%s\n'   "$C_DIM"  "$*" "$C_OFF"; }
hdr()  { printf '\n%s== %s ==%s\n'  "$C_B"    "$*" "$C_OFF"; }
die()  { printf '%s[fail]%s %s\n'   "$C_ERR"  "$C_OFF" "$*" >&2; exit 1; }

ASSUME_YES=0
ask() {   # ask "question" [y|n] -> 0=yes 1=no
	local q="$1" def="${2:-n}" a p
	[[ "$def" == "y" ]] && p="[Y/n]" || p="[y/N]"
	if [[ $ASSUME_YES -eq 1 || ! -t 0 ]]; then
		[[ $ASSUME_YES -eq 1 ]] && printf '%s %s -> %s (auto)\n' "$q" "$p" "$def"
		[[ "$def" == "y" ]] && return 0 || return 1
	fi
	read -r -p "$q $p " a || a=""
	a="${a:-$def}"
	[[ "${a,,}" == "y" || "${a,,}" == "yes" ]]
}

need_root() { [[ $EUID -eq 0 ]] || die "must run as root: sudo $0 $*"; }

# A readable copy of this script on disk, for installing it to /usr/local/bin.
#
# With `bash <(curl ...)` $0 is a pipe, not a file: it is already consumed, it
# cannot be rewound, and reading it again steals the text bash has not executed
# yet - which kills the running script mid-way. So in that case, fetch a fresh
# copy over the network instead of touching $0 at all.
# A runnable way to refer to this script, for messages. Under
# `bash -c "$(curl ...)"` (too long to work anyway past 128 KB) $0 is literally "bash"; telling someone to run
# `bash bash setup` helps nobody.
self_invocation() {
	if [[ -x "/usr/local/bin/$SELF_NAME" ]]; then
		printf '%s' "$SELF_NAME"
	elif [[ -f "$0" && -r "$0" ]]; then
		printf 'bash %s' "$0"
	else
		printf 'bash smart_caddy.sh'   # after: curl -fsSL "$SELF_URL" -o smart_caddy.sh
	fi
}

# Is the install actually complete, or did something stop halfway?
install_is_complete() {
	[[ -r "$CONF_FILE" ]] && [[ -x "/usr/local/bin/$SELF_NAME" ]]
}

self_source() {
	local f; f="$(readlink -f "$0" 2>/dev/null || echo "$0")"
	if [[ -f "$f" && -r "$f" && -s "$f" ]]; then
		printf '%s\n' "$f"; return 0
	fi
	have curl || return 1
	local tmp; tmp="$(mktemp /tmp/smart-caddy.XXXXXX.sh)"
	if curl -fsSL "$SELF_URL" -o "$tmp" 2>/dev/null && [[ -s "$tmp" ]] \
	   && bash -n "$tmp" 2>/dev/null && grep -q 'smart-caddy' "$tmp"; then
		printf '%s\n' "$tmp"; return 0
	fi
	rm -f "$tmp"; return 1
}
have()      { command -v "$1" >/dev/null 2>&1; }

# prompt VARNAME "question" ["default"] - reads into VARNAME
prompt() {
	local __v="$1" q="$2" def="${3:-}" ans=""
	if [[ ! -t 0 ]]; then printf -v "$__v" '%s' "$def"; return; fi
	if [[ -n "$def" ]]; then
		read -r -p "  $q [$def]: " ans; ans="${ans:-$def}"
	else
		read -r -p "  $q: " ans
	fi
	printf -v "$__v" '%s' "$ans"
}

# =============================================================================
#  File-permission safety
#
#  Caddy's systemd unit runs as an unprivileged user, so every file it reads
#  must stay readable by that user. Writing via `mktemp` + `mv` silently
#  replaces mode and ownership with 0600 root:root and breaks every later
#  reload with "permission denied". Always write through these helpers.
# =============================================================================

# Replace a file's contents in place, keeping its inode, mode and ownership.
write_inplace() {
	local dest="$1" src="$2"
	if [[ -e "$dest" ]]; then
		cat "$src" > "$dest"        # truncate + write: inode, mode, owner kept
	else
		install -m 0644 "$src" "$dest"
	fi
	rm -f "$src"
}

caddy_group() {
	if [[ -n "${CADDY_GROUP:-}" ]] && getent group "$CADDY_GROUP" >/dev/null 2>&1; then
		echo "$CADDY_GROUP"
	elif getent group caddy >/dev/null 2>&1; then
		echo caddy
	else
		echo root
	fi
}

caddy_can_read() {   # caddy_can_read <path>
	id -u "$CADDY_USER" >/dev/null 2>&1 || return 0   # no such user: skip check
	sudo -u "$CADDY_USER" test -r "$1" 2>/dev/null
}

fix_perms() {
	local grp; grp="$(caddy_group)"
	local changed=0
	if [[ -f "$CADDYFILE" ]]; then
		chown "root:${grp}" "$CADDYFILE" 2>/dev/null || true
		chmod 0644 "$CADDYFILE"           2>/dev/null || true
		changed=1
	fi
	if [[ -d "$SITES_DIR" ]]; then
		chown -R "root:${grp}" "$SITES_DIR" 2>/dev/null || true
		chmod 0755 "$SITES_DIR"             2>/dev/null || true
		find "$SITES_DIR" -type f -name '*.caddy' -exec chmod 0644 {} + 2>/dev/null || true
		changed=1
	fi
	[[ $changed -eq 1 ]] || return 0
	return 0
}

# =============================================================================
#  Helpers
# =============================================================================
bind_line() {
	# Must return 0 even with no FRONT_IP: it runs inside `{ ... } > file`
	# groups, where a non-zero status would abort the write under set -e.
	# Behind a front proxy only that proxy may reach Caddy, so loopback.
	if [[ -n "$(caddy_front_port)" ]]; then printf '\tbind 127.0.0.1\n'; return 0; fi
	[[ -n "$FRONT_IP" ]] || return 0
	printf '\tbind %s\n' "$FRONT_IP"
}

# =============================================================================
#  Front proxy
#
#  Some servers put another program on :80/:443 - an SNI proxy such as
#  DNSGuard - that hands the names it does not serve itself to Caddy on a
#  loopback port, with a PROXY protocol header. Caddy's global options then
#  carry 'https_port <n>' with n != 443. Sites on such a box are ordinary
#  HTTPS sites bound to 127.0.0.1, NOT Xray fallbacks.
# =============================================================================

# Caddy's https_port when it is not 443, i.e. something in front hands
# traffic over. Empty (and status 0) on a normal box.
caddy_front_port() {
	[[ -r "$CADDYFILE" ]] || return 0
	awk '
		NR == 1 && $0 !~ /^[ \t]*\{[ \t]*$/ { exit }
		/^\}/ { exit }
		{ if (match($0, /^[ \t]*https_port[ \t]+[0-9]+/)) {
			n = $0; gsub(/[^0-9]/, "", n); if (n != "443") print n; exit } }
	' "$CADDYFILE" 2>/dev/null || true
}

# Caddy's own http->https redirect is off (front proxies often do that), so
# every HTTPS site needs an explicit one.
caddy_redirects_off() {
	grep -qE '^\s*auto_https\s+(disable_redirects|off)' "$CADDYFILE" 2>/dev/null
}

# A plain redirect block for the http:// side of a site behind a front proxy.
redirect_block() {
	printf '\n# http -> https (Caddy'"'"'s automatic redirect is off on this server)\n'
	printf 'http://%s {\n\tbind 127.0.0.1\n\tredir https://{host}{uri} permanent\n}\n' "$1"
}

# DNSGuard keeps its list of names to hand over in its .env
DNSGUARD_ENV="/opt/dnsguard/.env"
dnsguard_present() {
	[[ -r "$DNSGUARD_ENV" ]] && grep -qE '^SNI_LOCAL=.+' "$DNSGUARD_ENV"
}

# Does DNSGuard already hand <domain> to Caddy? (PUBLIC_DOMAIN and its
# subdomains, plus SNI_LOCAL_NAMES)
dnsguard_covers() {
	local d="${1,,}" n names
	names="$(grep -oP '^PUBLIC_DOMAIN=\K.*' "$DNSGUARD_ENV" | head -1 || true),$(grep -oP '^SNI_LOCAL_NAMES=\K.*' "$DNSGUARD_ENV" | head -1 || true)"
	IFS=',' read -ra names <<<"${names// /}"
	for n in "${names[@]}"; do
		n="${n,,}"; n="${n%.}"
		[[ -z "$n" ]] && continue
		[[ "$d" == "$n" || "$d" == *".$n" ]] && return 0
	done
	return 1
}

# Add <domain> to DNSGuard's SNI_LOCAL_NAMES and restart it (a few seconds,
# DNS included) so it starts handing that name to Caddy.
dnsguard_add_name() {
	local d="$1" cur bak
	dnsguard_covers "$d" && { ok "DNSGuard already hands $d to Caddy"; return 0; }
	bak="$(mktemp)"; cp -p "$DNSGUARD_ENV" "$bak"
	cur="$(grep -oP '^SNI_LOCAL_NAMES=\K.*' "$DNSGUARD_ENV" | head -1 || true)"
	if grep -q '^SNI_LOCAL_NAMES=' "$DNSGUARD_ENV"; then
		sed -i "s|^SNI_LOCAL_NAMES=.*|SNI_LOCAL_NAMES=${cur:+$cur,}$d|" "$DNSGUARD_ENV"
	else
		printf 'SNI_LOCAL_NAMES=%s\n' "$d" >> "$DNSGUARD_ENV"
	fi
	[[ -n "$ACTIVITY_DIFF" ]] && diff -u --label "a$DNSGUARD_ENV" --label "b$DNSGUARD_ENV" \
		"$bak" "$DNSGUARD_ENV" | grep -vE '^[-+ ](ADMIN_KEY|TOKEN|BOT_TOKEN|NODE_KEY|SNI_PASS)=' \
		>> "$ACTIVITY_DIFF" 2>/dev/null || true
	rm -f "$bak"
	if [[ "${SMART_CADDY_SOURCE:-}" == "panel" ]]; then
		if command -v systemd-run >/dev/null 2>&1; then
			systemd-run --quiet --no-block --on-active=1s systemctl restart dnsguard 2>/dev/null || true
		else
			nohup sh -c 'sleep 1; systemctl restart dnsguard' </dev/null >/dev/null 2>&1 &
		fi
		ok "DNSGuard will reload with $d in 1s (deferred so the panel finishes cleanly)"
	elif systemctl restart dnsguard 2>/dev/null; then
		ok "DNSGuard now hands $d to Caddy (restarted it - DNS paused for a few seconds)"
	else
		warn "added $d to SNI_LOCAL_NAMES but could not restart dnsguard - restart it by hand"
	fi
}

# After writing a site behind a front proxy: make sure the front proxy will
# actually send this name to Caddy, or say what is missing.
front_register() {
	local d="$1" fp; fp="$(caddy_front_port)"
	[[ -n "$fp" ]] || return 0
	if sni_mode_on; then ok "Caddy's SNI router hands $d to the site"; return 0; fi
	if dnsguard_present; then
		dnsguard_covers "$d" && { ok "DNSGuard already hands $d to Caddy"; return 0; }
		info "DNSGuard owns :80/:443 and only hands over the names it knows"
		if ask "Add $d to DNSGuard's SNI_LOCAL_NAMES now? (restarts DNSGuard for a few seconds)" y; then
			dnsguard_add_name "$d"
		else
			warn "$d will not be reachable until DNSGuard hands it over"
			dim "add it to SNI_LOCAL_NAMES in $DNSGUARD_ENV and restart dnsguard"
		fi
	else
		info "the program on :443 ($(port_owner 443)) must hand $d to Caddy on 127.0.0.1:$fp"
		dim "with a PROXY protocol header - otherwise the site stays unreachable"
	fi
}

certbot_cert()   { printf '%s/%s/fullchain.pem' "$LE_LIVE" "$1"; }
certbot_key()    { printf '%s/%s/privkey.pem'   "$LE_LIVE" "$1"; }
caddy_cert_dir() { printf '%s/certificates/%s/%s' "$CADDY_DATA" "$ACME_HOST" "$1"; }
site_file()      { printf '%s/%s.caddy' "$SITES_DIR" "$1"; }

# Sites on Cloudflare DNS name {env.CF_API_TOKEN}; systemd gives it to the
# running Caddy, and every validate needs it too or the DNS module refuses.
caddy_validate() { CF_API_TOKEN="$(cf_token)" caddy validate --config "$CADDYFILE"; }

caddy_has_cert() { [[ -f "$(caddy_cert_dir "$1")/$1.crt" ]]; }

# Which certificate files exist for a domain, whether or not a site uses them.
stored_cert_kind() {   # -> certbot | caddy | none
	local d="$1"
	[[ -f "$(certbot_cert "$d")" ]] && { echo certbot; return; }
	caddy_has_cert "$d" && { echo caddy; return; }
	echo none
}

# Does a site file have an HTTPS block? A plain http:// block next to one is
# only the redirect written behind a front proxy - that site is still HTTPS.
has_https_block() { grep -E '^[A-Za-z0-9*]' "$1" 2>/dev/null | grep -qv '^http://'; }

# Which certificate a site actually serves. A leftover certbot copy must not
# hide the fact that Caddy is the one issuing and renewing it.
cert_kind() {   # -> certbot | caddy | internal | none
	local d="$1" f; f="$(site_file "$d")"
	[[ -f "$f" ]] || { stored_cert_kind "$d"; return; }
	if   grep -qE '^\s*tls\s+internal' "$f"; then echo internal
	elif grep -qE '^\s*tls\s+/' "$f";      then echo certbot
	elif ! has_https_block "$f";           then echo none
	elif caddy_has_cert "$d";               then echo caddy
	else echo none; fi
}

cert_expiry() {
	local d="$1" f=""
	case "$(cert_kind "$d")" in
		certbot) f="$(certbot_cert "$d")" ;;
		caddy)   f="$(caddy_cert_dir "$d")/$d.crt" ;;
		*) return 1 ;;
	esac
	openssl x509 -in "$f" -noout -enddate 2>/dev/null | cut -d= -f2
}

valid_domain() { [[ "$1" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$ ]]; }

normalize_target() {
	local t="$1"
	[[ "$t" =~ ^[0-9]+$ ]] && t="127.0.0.1:$t"
	[[ "$t" =~ ^(https?|h2c)://[a-zA-Z0-9._-]+(:[0-9]+)?(/.*)?$ ]] && { echo "$t"; return; }
	[[ "$t" =~ ^[a-zA-Z0-9._-]+:[0-9]+$ ]] || return 1
	echo "$t"
}

# host:port of a target, with any scheme and path stripped (for reachability tests)
target_hostport() {
	local t="${1#*://}"; t="${t%%/*}"; echo "$t"
}

# What kind of thing is this backend? Echoes "<kind> <value>".
#   proxy     a service to reverse-proxy to (local port, or someone else's site)
#   files     a directory served straight off disk
#   redirect  send visitors somewhere else entirely
#   respond   a bare status code, e.g. 404 around a panel on a hidden path
classify_target() {
	local t="$1"
	case "$t" in
		redirect:*) printf 'redirect %s\n' "${t#redirect:}"; return 0 ;;
		redir:*)    printf 'redirect %s\n' "${t#redir:}";    return 0 ;;
		respond:[1-5][0-9][0-9]) printf 'respond %s\n' "${t#respond:}"; return 0 ;;
		/*)         printf 'files %s\n'    "${t%/}";         return 0 ;;
	esac
	if [[ "$t" =~ ^[0-9]+$ ]]; then printf 'proxy 127.0.0.1:%s\n' "$t"; return 0; fi
	if [[ "$t" =~ ^https?://[a-zA-Z0-9._-]+(:[0-9]+)?(/.*)?$ ]]; then printf 'proxy %s\n' "$t"; return 0; fi
	# h2c://host:port - cleartext HTTP/2, what Xray XHTTP and gRPC inbounds speak
	if [[ "$t" =~ ^h2c://[a-zA-Z0-9._-]+:[0-9]+$ ]]; then printf 'proxy %s\n' "$t"; return 0; fi
	if [[ "$t" =~ ^[a-zA-Z0-9._-]+:[0-9]+$ ]]; then printf 'proxy %s\n' "$t"; return 0; fi
	if valid_domain "$t"; then printf 'proxy https://%s\n' "$t"; return 0; fi
	return 1
}

# A named host is somebody else's site; loopback or a bare IP is our own box.
# This decides the Host header: a remote vhost needs its own name to match.
target_is_remote() {
	local h; h="$(target_hostport "$1")"; h="${h%:*}"
	case "$h" in 127.0.0.1|::1|localhost|0.0.0.0) return 1 ;; esac
	if [[ "$h" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then return 1; fi
	return 0
}

# Normalize "/a/b/" or "a/b" -> "/a/b"
clean_path() { local p="/${1#/}"; p="${p%/}"; [[ -z "$p" ]] && p="/"; echo "$p"; }

# Last error Caddy logged, used to explain a failed reload.
last_caddy_error() {
	journalctl -u caddy --since "30 seconds ago" --no-pager 2>/dev/null \
		| grep -iE 'error|denied|already in use' | tail -5 || true
}

# --- safe apply: validate -> reload, rollback on failure ---------------------
_rb_new=()        # files to delete on rollback
_rb_old=()        # "path|backup" pairs to restore on rollback

stage_new()  { _rb_new+=("$1"); }
stage_edit() { local b; b=$(mktemp); cp "$1" "$b"; _rb_old+=("$1|$b"); }

rollback() {
	local f e p
	for f in "${_rb_new[@]:-}"; do [[ -n "$f" ]] && rm -f "$f"; done
	for e in "${_rb_old[@]:-}"; do
		[[ -z "$e" ]] && continue
		p="${e%%|*}"
		cat "${e##*|}" > "$p"        # in place: keeps mode and owner
		rm -f "${e##*|}"
	done
	_rb_new=(); _rb_old=()
}
clear_stage() {
	local e
	for e in "${_rb_old[@]:-}"; do [[ -n "$e" ]] && rm -f "${e##*|}"; done
	_rb_new=(); _rb_old=()
}

apply() {
	local log; log=$(mktemp)

	ensure_sites_import
	# a new bind address needs HTTP/3 off too when UDP 443 is taken
	ensure_front_proxy
	if [[ $FRONT_PROXY_CHANGED -eq 1 ]]; then
		if caddy_validate >/dev/null 2>&1; then
			clear_stage
			systemctl restart caddy 2>/dev/null && ok "Caddy restarted behind front proxy" \
				|| { warn "Caddy did not start:"; last_caddy_error | sed 's/^/       /'; }
		else
			rollback; warn "Caddy rejected the front-proxy change - files restored"
		fi
	fi
	ensure_h3_off
	ensure_real_ip quiet
	# names the SNI router hands to Xray: their listener for Xray's fallback
	sni_fallback_sync

	# the running Caddy gets the Cloudflare token from systemd; validate needs it too
	if ! caddy_validate >"$log" 2>&1; then
		grep -iE 'error|invalid|cannot|ambiguous' "$log" | head -20 >&2 || cat "$log" >&2
		rm -f "$log"; rollback
		die "Caddy config is invalid - everything was rolled back, Caddy untouched."
	fi
	rm -f "$log"

	# Make sure Caddy can still read what we just wrote before asking it to reload.
	if ! caddy_can_read "$CADDYFILE"; then
		warn "user '$CADDY_USER' cannot read $CADDYFILE - repairing permissions"
		fix_perms
	fi

	if systemctl reload caddy 2>/dev/null; then
		activity_diff
		clear_stage
		ok "Caddy reloaded with no downtime."
		sni_fallback_xray
		return 0
	fi

	# --- reload failed: explain, try one targeted repair -------------------
	local err; err="$(last_caddy_error)"

	if grep -qi 'permission denied' <<<"$err"; then
		warn "reload failed: Caddy cannot read its config file."
		fix_perms
		if systemctl reload caddy 2>/dev/null; then
			activity_diff
			clear_stage
			ok "Permissions repaired, Caddy reloaded."
			sni_fallback_xray
			return 0
		fi
		err="$(last_caddy_error)"
	fi

	if grep -qi 'address already in use' <<<"$err"; then
		warn "reload failed: port already in use by another process."
		dim "A site block without 'bind' makes Caddy listen on 0.0.0.0, which"
		dim "collides with anything else on :80/:443 on this machine."
		if [[ -n "$FRONT_IP" ]]; then
			echo
			info "Blocks missing 'bind':"
			find_unbound_blocks || dim "(none found - check other services with: ss -tnlp)"
			dim "Fix with:  $SELF_NAME fixbind"
		fi
	fi

	printf '%s\n' "$err" | sed 's/^/       /' >&2
	rollback
	systemctl reload caddy >/dev/null 2>&1 || true
	die "Reload failed - changes rolled back."
}

# =============================================================================
#  install
# =============================================================================
# =============================================================================
#  Bootstrap: install Caddy, then walk through the whole setup
# =============================================================================

detect_pkg() {
	if   have apt-get; then echo apt
	elif have dnf;     then echo dnf
	elif have yum;     then echo yum
	elif have pacman;  then echo pacman
	elif have apk;     then echo apk
	else echo unknown; fi
}

install_caddy() {
	local pm; pm="$(detect_pkg)"
	info "installing Caddy via $pm"
	case "$pm" in
		apt)
			export DEBIAN_FRONTEND=noninteractive
			apt-get install -y debian-keyring debian-archive-keyring apt-transport-https curl gnupg >/dev/null
			curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' \
				| gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
			curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' \
				> /etc/apt/sources.list.d/caddy-stable.list
			chmod o+r /usr/share/keyrings/caddy-stable-archive-keyring.gpg
			chmod o+r /etc/apt/sources.list.d/caddy-stable.list
			apt-get update -qq
			apt-get install -y caddy
			;;
		dnf)
			dnf install -y 'dnf-command(copr)' dnf-plugins-core >/dev/null 2>&1 || true
			dnf copr enable -y @caddy/caddy
			dnf install -y caddy
			;;
		yum)
			yum install -y yum-plugin-copr >/dev/null 2>&1 || true
			yum copr enable -y @caddy/caddy
			yum install -y caddy
			;;
		pacman) pacman -Syu --noconfirm caddy ;;
		apk)    apk add --no-cache caddy ;;
		*) die "unknown package manager - install Caddy first: https://caddyserver.com/docs/install" ;;
	esac
	have caddy || die "Caddy still not on PATH after installing"
	ok "Caddy $(caddy version 2>/dev/null | head -1)"
}

# Best-effort helper install. Takes alternative package names for the same
# tool (dnsutils on Debian is bind-utils on Fedora) and tries them one at a
# time - passing both to one invocation fails the whole command.
install_optional() {
	local pm pkg; pm="$(detect_pkg)"
	for pkg in "$@"; do
		case "$pm" in
			apt)    DEBIAN_FRONTEND=noninteractive apt-get install -y "$pkg" >/dev/null 2>&1 && return 0 ;;
			dnf)    dnf install -y "$pkg"    >/dev/null 2>&1 && return 0 ;;
			yum)    yum install -y "$pkg"    >/dev/null 2>&1 && return 0 ;;
			pacman) pacman -S --noconfirm "$pkg" >/dev/null 2>&1 && return 0 ;;
			apk)    apk add --no-cache "$pkg"    >/dev/null 2>&1 && return 0 ;;
			*) return 0 ;;
		esac
	done
	return 0
}

# What already owns :80/:443, so setup can explain itself instead of colliding.
# Deliberately avoids gawk's 3-argument match(): Debian ships mawk, where that
# is a syntax error rather than a graceful failure.
# With FRONT_IP set, only listeners on that address or on every address
# count: a service on another IP of a multi-address box is no conflict.
port_owner() {
	local p=":$1"
	ss -tnlpH 2>/dev/null | awk -v p="$p" -v ip="$FRONT_IP" '
		{
			a = $4
			if (length(a) >= length(p) && substr(a, length(a) - length(p) + 1) == p) {
				h = substr(a, 1, length(a) - length(p))
				sub(/%.*$/, "", h)
				if (ip != "" && h != ip && h != "0.0.0.0" && h != "*" && h != "[::]") next
				print; exit
			}
		}' | sed -n 's/.*users:((\"\([^\"]*\)\".*/\1/p'
}

cmd_setup() {
	need_root setup
	local do_panel="" panel_domain="" panel_user="admin"
	local first_domain="" first_target="" email="" ip=""

	# setup is a wizard; with stdin on a pipe every prompt silently takes its
	# default, which is how people end up with the wrong address configured.
	# 'curl ... | bash' hits exactly this, so name the working form.
	if [[ ! -t 0 ]]; then
		warn "stdin is not a terminal, so setup cannot ask you anything"
		dim "it would silently accept every default. Run it one of these ways:"
		dim "    curl -fsSL $SELF_URL -o smart_caddy.sh && sudo bash smart_caddy.sh setup"
		die "refusing to guess"
	fi

	printf '\n%s┌──────────────────────────────────────────┐%s\n' "$C_B" "$C_OFF"
	printf '%s│  smart-caddy setup                       │%s\n'   "$C_B" "$C_OFF"
	printf '%s└──────────────────────────────────────────┘%s\n'   "$C_B" "$C_OFF"

	hdr "Looking around"

	local pm; pm="$(detect_pkg)"
	[[ "$pm" == unknown ]] && warn "unrecognised package manager" || ok "package manager: $pm"

	if have caddy; then
		ok "Caddy is installed - $(caddy version 2>/dev/null | head -1)"
	else
		warn "Caddy is not installed"
		if ask "Install it now from the official repository?" y; then
			install_caddy
		else
			die "Caddy is required. https://caddyserver.com/docs/install"
		fi
	fi

	have python3 || { warn "python3 missing (needed for the web panel)"; install_optional python3; }
	have setfacl || install_optional acl
	have dig     || install_optional dnsutils bind-utils bind9-dnsutils
	have nc      || install_optional netcat-openbsd netcat

	# --- addresses ---
	local ips; mapfile -t ips < <(ip -4 -o addr show scope global 2>/dev/null \
		| awk '{print $4}' | cut -d/ -f1)
	if [[ ${#ips[@]} -eq 0 ]]; then
		warn "no global IPv4 address found"
	elif [[ ${#ips[@]} -eq 1 ]]; then
		ok "one public address: ${ips[0]} - no bind needed"
		ip=""
	else
		ok "several addresses: ${ips[*]}"
	fi

	# --- who holds the web ports ---
	local o80 o443; o80="$(port_owner 80)"; o443="$(port_owner 443)"
	local blocked=0
	[[ -n "$o80"  ]] && { warn ":80 is held by '$o80'";  blocked=1; }
	[[ -n "$o443" ]] && { warn ":443 is held by '$o443'"; blocked=1; }
	[[ $blocked -eq 0 ]] && ok ":80 and :443 are free"

	if [[ $blocked -eq 1 && -n "$(caddy_front_port)" ]]; then
		ok "that program hands traffic to Caddy on 127.0.0.1:$(caddy_front_port) - sites will sit behind it"
		dnsguard_present && dim "it is DNSGuard: new domains are added to its SNI_LOCAL_NAMES for you"
		blocked=0
	fi
	if [[ $blocked -eq 1 ]]; then
		echo
		dim "Caddy cannot share a port with another process. Your options:"
		dim "  * if that is Xray, keep it and put sites behind its fallback:"
		dim "        smart-caddy add <domain> <port> --behind-xray"
		dim "  * if it is an old nginx/apache you no longer want, stop it first"
		dim "  * or give Caddy its own IP on a multi-address host"
		echo
		if [[ ${#ips[@]} -gt 1 ]]; then
			dim "You have more than one address, so Caddy can take a free one."
		fi
		ask "Continue with setup anyway?" y || { info "stopped"; exit 0; }
	fi

	# --- questions ---
	hdr "A few questions"

	if [[ ${#ips[@]} -gt 1 ]]; then
		dim "This host has several addresses. Caddy must be told which one to"
		dim "listen on, otherwise it grabs all of them and collides."
		while :; do
			prompt ip "Address for Caddy (one of: ${ips[*]})" "${ips[0]}"
			[[ " ${ips[*]} " == *" $ip "* ]] && break
			warn "'$ip' is not one of this host's addresses"
		done
	fi

	prompt email "Email for Let's Encrypt (expiry notices)" "admin@$(hostname -d 2>/dev/null || echo example.com)"

	if ask "Set up the web panel, so you can manage sites in a browser?" y; then
		do_panel=yes
		while :; do
			prompt panel_domain "Domain for the panel (e.g. caddy.example.com)"
			[[ -z "$panel_domain" ]] && { do_panel=""; break; }
			valid_domain "$panel_domain" && break
			warn "'$panel_domain' is not a valid domain"
		done
		[[ -n "$do_panel" ]] && prompt panel_user "Panel username" "admin"
	fi

	if ask "Add your first site now?" n; then
		while :; do
			prompt first_domain "Domain"
			[[ -z "$first_domain" ]] && break
			valid_domain "$first_domain" && break
			warn "not a valid domain"
		done
		[[ -n "$first_domain" ]] && prompt first_target "Backend (port, host:port, or https://host:port)"
	fi

	# --- do it ---
	hdr "Running install"
	local args=(install --yes --email "$email")
	[[ -n "$ip" ]] && args+=(--ip "$ip")
	cmd_install "${args[@]:1}"

	# cmd_install re-reads nothing, so pick the saved settings back up
	[[ -r "$CONF_FILE" ]] && . "$CONF_FILE"
	offer_import ask

	if [[ -n "$do_panel" ]]; then
		hdr "Setting up the web panel"
		cmd_panel "$panel_domain" --user "$panel_user" --yes || \
			warn "the panel step failed - you can retry with: $SELF_NAME panel"
	fi

	if [[ -n "$first_domain" && -n "$first_target" ]]; then
		hdr "Adding $first_domain"
		cmd_add "$first_domain" "$first_target" --yes || \
			warn "could not add $first_domain - try again with: $SELF_NAME add"
	fi

	hdr "Setup complete"
	dim "$SELF_NAME add <domain> <port>    add a site"
	dim "$SELF_NAME list                   see what you have"
	dim "$SELF_NAME doctor                 diagnose anything odd"
	[[ -n "$do_panel" ]] && dim "https://${panel_domain}      the web panel"
	echo
}

# Sites written by hand before smart-caddy existed sit in the Caddyfile,
# invisible to 'list' and the panel. Offer to adopt them. Never moves anyone's
# config behind their back: 'update' runs install --yes silently, so only an
# interactive run (or setup, which asks for real) imports.
offer_import() {
	local force_ask="${1:-}"
	[[ $ASSUME_YES -eq 1 && -z "$force_ask" ]] && return 0
	have python3 || return 0
	caddyfile_scan tsv 2>/dev/null | awk -F'\t' '$1=="site" && $5=="1"' | grep -q . || return 0
	hdr "Existing sites"
	info "the Caddyfile already serves sites smart-caddy does not manage yet:"
	caddyfile_scan tsv | awk -F'\t' '$1=="site" && $5=="1" { print "       " $6 }'
	if [[ ! -t 0 ]]; then
		dim "import them with: $SELF_NAME import   (or from the web panel)"
		return 0
	fi
	local was=$ASSUME_YES; ASSUME_YES=0
	if ask "Import them so the panel can show and edit them?" y; then
		( cmd_import --all ) || warn "import failed and was rolled back - nothing changed"
	else
		dim "later: $SELF_NAME import"
	fi
	ASSUME_YES=$was
}

cmd_install() {
	need_root install
	local ip="" email="" ip_given=0
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--ip)     ip="${2:?}"; ip_given=1; shift 2 ;;
			--email)  email="${2:?}";          shift 2 ;;
			--yes|-y) ASSUME_YES=1;            shift ;;
			*) die "unknown option: $1" ;;
		esac
	done

	have caddy || die "Caddy is not installed. See https://caddyserver.com/docs/install"
	[[ -f "$CADDYFILE" ]] || die "$CADDYFILE not found."

	hdr "1/9  Front IP"
	local ips; mapfile -t ips < <(ip -4 -o addr show scope global 2>/dev/null \
		| awk '{print $4}' | cut -d/ -f1)
	if [[ $ip_given -eq 0 ]]; then
		# Once every site lives in sites.d the Caddyfile holds no 'bind' at
		# all, so the saved setting and the site files count first.
		local existing=""
		[[ -n "$FRONT_IP" && " ${ips[*]} " == *" $FRONT_IP "* ]] && existing="$FRONT_IP"
		[[ -z "$existing" ]] && existing=$(cat "$CADDYFILE" "$SITES_DIR"/*.caddy 2>/dev/null \
			| grep -oP '^\s*bind\s+\K[0-9.]+' | grep -v '^127\.' | head -1 || true)
		if [[ -n "$existing" ]]; then
			ip="$existing"; info "keeping the address Caddy already uses: $ip"
		elif [[ ${#ips[@]} -eq 1 ]]; then
			ip=""; info "single-IP host (${ips[0]}) - no bind needed"
		elif [[ ${#ips[@]} -eq 0 ]]; then
			# No global IPv4: a v6-only box, or 'ip' is missing. Leaving bind
			# unset is the safe default - Caddy listens on everything.
			ip=""; warn "no global IPv4 address found - continuing without 'bind'"
			dim "pass --ip <address> if Caddy should listen on one address only"
		else
			warn "this host has several IPs: ${ips[*]}"
			warn "with more than one service on :80/:443, 'bind' is mandatory"
			die "re-run with --ip <address>, e.g. $0 install --ip ${ips[0]}"
		fi
	fi
	FRONT_IP="$ip"
	[[ -n "$FRONT_IP" ]] && ok "front IP: $FRONT_IP" || ok "no bind (single IP)"

	hdr "2/9  Backup"
	local bak="${CADDYFILE}.bak.$(date +%Y%m%d-%H%M%S)"
	cp -p "$CADDYFILE" "$bak"; ok "$bak"

	hdr "3/9  Sites directory and import line"
	mkdir -p "$SITES_DIR"
	if grep -qF "$SITES_DIR" "$CADDYFILE"; then
		ok "import line already present"
	else
		printf '\n# --- sites managed by %s ---\nimport %s/*.caddy\n' \
			"$SELF_NAME" "$SITES_DIR" >> "$CADDYFILE"
		ok "import line appended"
	fi

	hdr "4/9  Global options block"
	if ! grep -qE '^\s*\{\s*$' "$CADDYFILE"; then
		# no domain name on the host: Let's Encrypt refuses "admin@", so leave email out
		local hd; hd="$(hostname -d 2>/dev/null || true)"
		[[ -z "$email" && -n "$hd" ]] && email="admin@$hd"
		local tmp; tmp=$(mktemp)
		{ printf '{\n\tadmin 127.0.0.1:2019\n'; [[ -n "$email" ]] && printf '\temail %s\n' "$email"
		  printf '}\n\n'; cat "$CADDYFILE"; } > "$tmp"
		write_inplace "$CADDYFILE" "$tmp"     # keeps mode + ownership
		ok "added (email: ${email:-none})"
		ACME_EMAIL="$email"
	else
		ok "already present - left alone"
		ACME_EMAIL=$(grep -oP '^\s*email\s+\K\S+' "$CADDYFILE" | head -1 || true)
	fi
	ensure_front_proxy
	if [[ $FRONT_PROXY_CHANGED -eq 1 ]]; then
		if caddy_validate >/dev/null 2>&1; then
			clear_stage
			systemctl restart caddy 2>/dev/null && ok "Caddy restarted behind front proxy" \
				|| { warn "Caddy did not start:"; last_caddy_error | sed 's/^/       /'; }
		else
			rollback; warn "Caddy rejected the front-proxy change - files restored"
		fi
	fi
	ensure_h3_off
	ensure_real_ip

	hdr "5/9  File permissions"
	fix_perms
	if caddy_can_read "$CADDYFILE"; then
		ok "user '$CADDY_USER' can read $CADDYFILE"
	else
		warn "user '$CADDY_USER' still cannot read $CADDYFILE"
		dim "check: namei -l $CADDYFILE"
	fi

	hdr "6/9  certbot integration"
	if [[ -d /etc/letsencrypt ]]; then
		if have setfacl; then
			setfacl -R  -m "u:${CADDY_USER}:rX" /etc/letsencrypt/live /etc/letsencrypt/archive 2>/dev/null || true
			setfacl -dR -m "u:${CADDY_USER}:rX" /etc/letsencrypt/live /etc/letsencrypt/archive 2>/dev/null || true
			ok "ACL granted to user '$CADDY_USER'"
		else
			warn "setfacl not installed - Caddy will not be able to read certbot certs"
			dim "install with: apt install -y acl   (or dnf install -y acl)"
		fi
		mkdir -p /etc/letsencrypt/renewal-hooks/deploy
		cat > /etc/letsencrypt/renewal-hooks/deploy/00-reload-caddy.sh <<-EOF
			#!/bin/sh
			# installed by ${SELF_NAME}
			command -v setfacl >/dev/null 2>&1 && \\
			  setfacl -R -m u:${CADDY_USER}:rX /etc/letsencrypt/live /etc/letsencrypt/archive
			systemctl reload caddy
		EOF
		chmod +x /etc/letsencrypt/renewal-hooks/deploy/00-reload-caddy.sh
		ok "renewal hook installed"
	else
		info "certbot not present - Caddy will manage its own certificates"
	fi

	hdr "7/9  Saving settings"
	cat > "$CONF_FILE" <<-EOF
		# ${SELF_NAME} v${VERSION} - $(date -Is)
		CADDYFILE="${CADDYFILE}"
		SITES_DIR="${SITES_DIR}"
		CADDY_USER="${CADDY_USER}"
		CADDY_GROUP="$(caddy_group)"
		CADDY_DATA="${CADDY_DATA}"
		LE_LIVE="${LE_LIVE}"
		FRONT_IP="${FRONT_IP}"
		ACME_EMAIL="${ACME_EMAIL}"
		SRC_DIR="$(cd "$(dirname "$(readlink -f "$0" 2>/dev/null || echo .)")" 2>/dev/null && pwd || echo "")"
	EOF
	chmod 0644 "$CONF_FILE"; ok "$CONF_FILE"

	local src=""
	if src="$(self_source)"; then
		if [[ "$(readlink -f "$src")" != "/usr/local/bin/$SELF_NAME" ]]; then
			install -m 0755 "$src" "/usr/local/bin/$SELF_NAME"
			ok "command installed -> /usr/local/bin/$SELF_NAME"
		fi
		case "$src" in /tmp/smart-caddy.*.sh) rm -f "$src" ;; esac
	else
		warn "could not get a copy of this script to install"
		dim "download it to a file and run 'install' again, or set SMART_CADDY_URL"
	fi

	# Stash the web UI now, while we still know where the download landed.
	# After this the CLI runs from /usr/local/bin, where the .py never was.
	local ui_src
	if ui_src="$(find_ui_source)"; then
		mkdir -p "$(dirname "$UI_PY")"
		install -m 0755 "$ui_src" "$UI_PY"
		ok "web panel source stored -> $UI_PY"
		# a running panel keeps the old code in memory until it restarts
		if systemctl is-active --quiet smart-caddy-ui 2>/dev/null; then
			systemctl restart smart-caddy-ui >/dev/null 2>&1 \
				&& ok "web panel restarted on the new version" || true
		fi
	else
		info "smart_caddy_ui.py not found - the CLI works, 'panel' needs it"
		dim "put it next to this script and re-run install to enable the web panel"
	fi

	hdr "8/9  Checking 'bind' on existing blocks"
	if [[ -n "$FRONT_IP" ]] && find_unbound_blocks; then
		warn "the blocks above have no 'bind' - they will collide on :80/:443"
		if ask "Add 'bind $FRONT_IP' to them now?" y; then
			cmd_fixbind
		else
			dim "later: $SELF_NAME fixbind"
		fi
	else
		ok "all blocks are bound"
	fi

	hdr "9/9  Final check"
	sni_fallback_sync
	if caddy_validate >/dev/null 2>&1; then
		ok "config is valid"
		if systemctl reload caddy 2>/dev/null; then
			ok "Caddy reloaded"
			clear_stage
			sni_fallback_xray
		else
			warn "reload failed:"
			last_caddy_error | sed 's/^/       /'
			dim "run '$SELF_NAME doctor' for a full diagnosis"
			dim "clean backup: $bak"
		fi
	else
		warn "config still invalid:"
		caddy_validate 2>&1 | grep -i error | head -10 | sed 's/^/       /'
		dim "clean backup: $bak"
	fi

	offer_import

	hdr "Ready"
	dim "$SELF_NAME add panel.example.com 54321"
	dim "$SELF_NAME doctor"
}

# =============================================================================
#  fixbind
# =============================================================================
snippets_with_bind() {
	awk '
		/^[ \t]*\(/ { inside=1; name=$0; sub(/^[ \t]*\(/,"",name); sub(/\).*$/,"",name); has=0; next }
		inside && /^[ \t]*bind[ \t]/ { has=1 }
		inside && /^[ \t]*\}/ { if (has) print name; inside=0 }
	' "$CADDYFILE" | paste -sd'|' -
}

find_unbound_blocks() {
	local snips; snips="$(snippets_with_bind)"; [[ -z "$snips" ]] && snips="__none__"
	local out
	out=$(awk -v SNIPS="$snips" '
		function cntc(s, ch,   t){ t=s; return gsub(ch,"",t) }
		BEGIN{ depth=0; started=0 }
		{
			op=cntc($0,"{"); cl=cntc($0,"}")
			if (!started && op>0) {
				header=$0; started=1; hasbind=0
				isglobal  = ($0 ~ /^[ \t]*\{/)
				issnippet = ($0 ~ /^[ \t]*\(/)
				if ($0 ~ /[{ \t]bind[ \t]/) hasbind=1
				depth = op-cl
				if (depth<=0) {
					if (!isglobal && !issnippet && !hasbind) {
						h=header; sub(/[ \t]*\{.*$/,"",h); print h
					}
					started=0
				}
				next
			}
			if (started) {
				if ($0 ~ /^[ \t]*bind[ \t]/) hasbind=1
				if ($0 ~ ("^[ \t]*import[ \t]+(" SNIPS ")[ \t]*$")) hasbind=1
				depth += op-cl
				if (depth<=0) {
					if (!isglobal && !issnippet && !hasbind) {
						h=header; sub(/[ \t]*\{.*$/,"",h); print h
					}
					started=0
				}
			}
		}
	' "$CADDYFILE")
	[[ -z "$out" ]] && return 1
	printf '%s\n' "$out" | while read -r l; do dim "-> $l"; done
	return 0
}

cmd_fixbind() {
	need_root fixbind
	[[ -n "$FRONT_IP" ]] || die "FRONT_IP is not set. Run: $SELF_NAME install --ip <address>"
	local snips; snips="$(snippets_with_bind)"; [[ -z "$snips" ]] && snips="__none__"
	local tmp; tmp=$(mktemp)
	awk -v IP="$FRONT_IP" -v SNIPS="$snips" '
		function cntc(s, ch,   t){ t=s; return gsub(ch,"",t) }
		BEGIN{ depth=0; started=0; n=0 }
		{
			op=cntc($0,"{"); cl=cntc($0,"}")
			if (!started && op>0) {
				n=1; B[1]=$0; started=1; hasbind=0
				isglobal  = ($0 ~ /^[ \t]*\{/)
				issnippet = ($0 ~ /^[ \t]*\(/)
				if ($0 ~ /[{ \t]bind[ \t]/) hasbind=1
				depth = op-cl
				if (depth<=0) {                       # one-line block: expand it
					if (!isglobal && !issnippet && !hasbind) {
						h=$0; sub(/\{.*$/,"",h); gsub(/[ \t]+$/,"",h)
						b=$0; sub(/^[^{]*\{/,"",b); sub(/\}[ \t]*$/,"",b)
						gsub(/^[ \t]+/,"",b); gsub(/[ \t]+$/,"",b)
						printf "%s {\n\tbind %s\n", h, IP
						if (b != "") printf "\t%s\n", b
						printf "}\n"
					} else print $0
					started=0; n=0
				}
				next
			}
			if (started) {
				n++; B[n]=$0
				if ($0 ~ /^[ \t]*bind[ \t]/) hasbind=1
				if ($0 ~ ("^[ \t]*import[ \t]+(" SNIPS ")[ \t]*$")) hasbind=1
				depth += op-cl
				if (depth<=0) {
					print B[1]
					if (!isglobal && !issnippet && !hasbind) printf "\tbind %s\n", IP
					for (i=2;i<=n;i++) print B[i]
					started=0; n=0
				}
				next
			}
			print
		}
	' "$CADDYFILE" > "$tmp"

	if diff -q "$CADDYFILE" "$tmp" >/dev/null 2>&1; then
		rm -f "$tmp"; ok "every block already has 'bind'"; return
	fi
	stage_edit "$CADDYFILE"
	write_inplace "$CADDYFILE" "$tmp"      # keeps mode + ownership
	apply
	ok "'bind $FRONT_IP' added to blocks that were missing it"
}

# =============================================================================
#  add
# =============================================================================
# =============================================================================
#  Sitting behind an Xray fallback
#
#  When Xray owns :443 it terminates TLS itself and hands the decrypted stream
#  to a local port, optionally prefixed with a PROXY protocol header (xver).
#  So the web server behind it speaks plain HTTP on loopback, must parse that
#  header, and needs h2c because an "alpn h2" fallback arrives as cleartext
#  HTTP/2. Getting any one of those wrong looks like a dead port.
# =============================================================================

# First TCP port in a range that nothing is listening on and no other site uses.
pick_free_port() {
	local lo="${1:-8081}" hi="${2:-8199}" p
	for (( p = lo; p <= hi; p++ )); do
		ss -tnlH 2>/dev/null | grep -qE "[:.]${p}\b" && continue
		grep -rqs "127\.0\.0\.1:${p}\b" "$SITES_DIR" 2>/dev/null && continue
		printf '%s\n' "$p"; return 0
	done
	return 1
}

# Every fallback dest port Xray currently knows about, from whichever config
# file this box uses. Used to tell the user whether they still owe us a row.
xray_fallback_dests() {
	local f
	for f in /usr/local/x-ui/bin/config.json /usr/local/etc/xray/config.json \
	         /etc/xray/config.json /opt/xray/config.json; do
		[[ -r "$f" ]] || continue
		python3 -c '
import json, sys, re
try:
    cfg = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
out = set()
def walk(o):
    if isinstance(o, dict):
        if "dest" in o and not isinstance(o["dest"], (dict, list)):
            m = re.search(r"(\d+)\s*$", str(o["dest"]))
            if m:
                out.add(m.group(1))
        for v in o.values():
            walk(v)
    elif isinstance(o, list):
        for v in o:
            walk(v)
walk(cfg)
print("\n".join(sorted(out)))
' "$f" 2>/dev/null
	done | sort -u
}

# Caddy requires listener options in the global block, which must be the first
# block in the Caddyfile - so this is the one place we edit it directly.
ensure_global_server_block() {
	local addr="$1" tmp
	grep -qF "servers ${addr} {" "$CADDYFILE" && return 0

	tmp="$(mktemp)"
	if grep -qE '^\s*\{\s*$' "$CADDYFILE"; then
		awk -v addr="$addr" '
			BEGIN { done = 0 }
			{
				print
				if (!done && $0 ~ /^[ \t]*\{[ \t]*$/) {
					printf "\tservers %s {\n", addr
					print  "\t\tprotocols h1 h2c"
					print  "\t\tlistener_wrappers {"
					print  "\t\t\tproxy_protocol {"
					print  "\t\t\t\tallow 127.0.0.1/32"
					print  "\t\t\t}"
					print  "\t\t}"
					print  "\t\ttrusted_proxies static 127.0.0.1/32"
					print  "\t}"
					done = 1
				}
			}
		' "$CADDYFILE" > "$tmp"
	else
		{
			echo "{"
			printf '\tservers %s {\n' "$addr"
			echo -e "\t\tprotocols h1 h2c"
			echo -e "\t\tlistener_wrappers {"
			echo -e "\t\t\tproxy_protocol {"
			echo -e "\t\t\t\tallow 127.0.0.1/32"
			echo -e "\t\t\t}"
			echo -e "\t\t}"
			echo -e "\t\ttrusted_proxies static 127.0.0.1/32"
			echo -e "\t}"
			echo "}"
			echo
			cat "$CADDYFILE"
		} > "$tmp"
	fi
	# staged once per change: a second copy would roll back to the half-way state
	[[ " ${_rb_old[*]:-} " == *" $CADDYFILE|"* ]] || stage_edit "$CADDYFILE"
	write_inplace "$CADDYFILE" "$tmp"
}

# =============================================================================
#  HTTP/3 off when UDP 443 belongs to another program
#
#  Caddy serves HTTP/3 on UDP 443 next to every HTTPS site. A QUIC server on
#  the same box (Hysteria, e.g. the DNSGuard game accelerator) needs that
#  port too, and whoever starts second fails - typically Caddy after a
#  reboot. 'servers <ip>:443 { protocols h1 h2 }' keeps Caddy on TCP. Once
#  such a block is in the Caddyfile it counts as the decision, so addresses
#  added later get one as well, even while the other program is stopped.
# =============================================================================

# Name of a program other than Caddy on UDP :443 (any address), or empty.
udp443_owner() {
	ss -ulnpH 2>/dev/null | awk '$4 ~ /:443$/' \
		| sed -n 's/.*users:(("\([^"]*\)".*/\1/p' | grep -vx caddy | head -1 || true
}

# Listener addresses (ip:443) that already have HTTP/3 off in the global block.
h3_off_addrs() {
	[[ -r "$CADDYFILE" ]] || return 0
	awk '
		!inb && match($0, /^[ \t]*servers[ \t]+[^ \t{]*:443[ \t]*\{/) {
			a = $0; sub(/^[ \t]*servers[ \t]+/, "", a); sub(/[ \t]*\{.*$/, "", a)
			inb = 1; d = 1; next
		}
		inb {
			if ($0 ~ /^[ \t]*protocols[ \t]/ && $0 !~ /h3/) print a
			o = $0; c = $0
			d += gsub(/\{/, "", o) - gsub(/\}/, "", c)
			if (d <= 0) inb = 0
		}
	' "$CADDYFILE" 2>/dev/null || true
}

# Addresses Caddy serves HTTPS on: every public 'bind' of a site, or ':443'
# when sites are not bound at all.
caddy_https_addrs() {
	local ips
	ips=$( { [[ -n "$FRONT_IP" ]] && echo "$FRONT_IP"
		cat "$CADDYFILE" "$SITES_DIR"/*.caddy 2>/dev/null \
			| grep -oP '^\s*bind\s+\K[0-9.]+(\s+[0-9.]+)*' | tr ' \t' '\n\n'
	} | grep -E '^[0-9]+(\.[0-9]+){3}$' | grep -v '^127\.' | sort -u || true)
	if [[ -n "$ips" ]]; then sed 's/$/:443/' <<<"$ips"; else echo ":443"; fi
}

# Does Caddy have to leave UDP 443 alone?
h3_must_be_off() {
	[[ -n "$(caddy_front_port)" ]] && return 1     # Caddy is not on :443 at all
	[[ -n "$(udp443_owner)" ]] && return 0
	[[ -f /etc/systemd/system/dnsguard-accel.service ]] && return 0
	[[ -n "$(h3_off_addrs)" ]]                      # decided earlier
}

# ensure_h3_off [quiet] - add/repair 'protocols h1 h2' for every HTTPS address.
# Sets H3_CHANGED=1 when the Caddyfile was edited; always returns 0.
H3_CHANGED=0
ensure_h3_off() {
	H3_CHANGED=0
	[[ -f "$CADDYFILE" ]] || return 0
	h3_must_be_off || return 0
	local quiet="${1:-}" a have tmp staged=0 who
	have=" $(h3_off_addrs | tr '\n' ' ') "
	who="$(udp443_owner)"
	while read -r a; do
		[[ -z "$a" || "$have" == *" $a "* ]] && continue
		if [[ $staged -eq 0 && " ${_rb_old[*]:-} " != *" $CADDYFILE|"* ]]; then
			stage_edit "$CADDYFILE"; staged=1
		fi
		tmp="$(mktemp)"
		if grep -qE "^[[:space:]]*servers[[:space:]]+${a//./\\.}[[:space:]]*\{" "$CADDYFILE"; then
			# a block for this address exists: (re)write its protocols line
			awk -v addr="$a" '
				!inb && $0 ~ /^[ \t]*servers[ \t]/ {
					h = $0; sub(/^[ \t]*servers[ \t]+/, "", h); sub(/[ \t]*\{.*$/, "", h)
					if (h == addr) { print; print "\t\tprotocols h1 h2"; inb = 1; d = 1; next }
				}
				inb {
					if ($0 ~ /^[ \t]*protocols[ \t]/) next
					o = $0; c = $0
					d += gsub(/\{/, "", o) - gsub(/\}/, "", c)
					if (d <= 0) inb = 0
				}
				{ print }
			' "$CADDYFILE" > "$tmp"
		elif grep -qE '^\s*\{\s*$' "$CADDYFILE"; then
			awk -v addr="$a" '
				{ print }
				!done && $0 ~ /^[ \t]*\{[ \t]*$/ {
					print "\t# no HTTP/3: UDP 443 is used by another program (smart-caddy)"
					printf "\tservers %s {\n\t\tprotocols h1 h2\n\t}\n", addr
					done = 1
				}
			' "$CADDYFILE" > "$tmp"
		else
			{
				echo "{"
				echo -e "\t# no HTTP/3: UDP 443 is used by another program (smart-caddy)"
				printf '\tservers %s {\n\t\tprotocols h1 h2\n\t}\n' "$a"
				echo "}"
				echo
				cat "$CADDYFILE"
			} > "$tmp"
		fi
		write_inplace "$CADDYFILE" "$tmp"
		H3_CHANGED=1
		[[ -n "$quiet" ]] || ok "HTTP/3 off on $a${who:+ (UDP 443 is used by '$who')}"
	done < <(caddy_https_addrs)
	return 0
}

# =============================================================================
#  Real visitor IP behind Cloudflare
#
#  For CDN traffic {remote_host} is a Cloudflare edge, and Xray's gRPC
#  transport (it trusts X-Real-IP) logged those as client IPs. Every public
#  listener trusts Cloudflare's ranges and reads CF-Connecting-IP from them
#  only, so {client_ip} is the visitor and a direct client cannot spoof it.
#  Site files from older versions are brought up to date here as well.
# =============================================================================

CF_RANGES="173.245.48.0/20 103.21.244.0/22 103.22.200.0/22 103.31.4.0/22 141.101.64.0/18 108.162.192.0/18 190.93.240.0/20 188.114.96.0/20 197.234.240.0/22 198.41.128.0/17 162.158.0.0/15 104.16.0.0/13 104.24.0.0/14 172.64.0.0/13 131.0.72.0/22 2400:cb00::/32 2606:4700::/32 2803:f800::/32 2405:b500::/32 2405:8100::/32 2a06:98c0::/29 2c0f:f248::/32"
FASTLY_RANGES="23.235.32.0/20 43.249.72.0/22 74.122.24.0/22 90.98.0.0/17 90.98.128.0/18 103.244.50.0/24 103.245.222.0/23 103.245.224.0/24 104.156.80.0/20 140.248.64.0/18 140.248.128.0/17 146.75.0.0/17 151.101.0.0/16 157.52.64.0/18 167.82.0.0/17 167.82.128.0/20 167.82.160.0/20 167.82.224.0/20 172.111.64.0/18 185.31.16.0/22 199.27.72.0/21 199.232.0.0/16 2a04:4e40::/32 2a04:4e42::/31 2a04:4e44::/32"

ip_is_cloudflare() {
	python3 -c 'import ipaddress, sys
ip = ipaddress.ip_address(sys.argv[1])
sys.exit(0 if any(ip in ipaddress.ip_network(n) for n in sys.argv[2].split() if ip.version == ipaddress.ip_network(n).version) else 1)' \
		"$1" "$CF_RANGES" 2>/dev/null
}

# doctor: x-ui panel / subscription behind a Caddy site - the mistakes that
# look like "502" or "sub link does not work" (read-only)
# xui_doctor [fix] - with "fix" (smart-caddy xui fix) it also changes x-ui:
# Listen IP 127.0.0.1, no own certificate where Caddy proxies plain HTTP,
# Sub URI = the site's address. Backup first; prints RESTART when x-ui must.
xui_doctor() {
	local line mode="${1:-check}" restart=0
	while IFS= read -r line; do
		case "$line" in
			"OK "*)      ok "${line#OK }" ;;
			"WARN "*)    warn "${line#WARN }" ;;
			"FIX "*)     [[ "$mode" == fix ]] || dim "fix: ${line#FIX }" ;;
			"DIM "*)     dim "${line#DIM }" ;;
			"SET "*)     ok "x-ui: ${line#SET }" ;;
			"BACKUP "*)  dim "x-ui database backup: ${line#BACKUP }" ;;
			RESTART)     restart=1 ;;
		esac
	done < <(python3 - "$XUI_DB" "$SITES_DIR" "$mode" "$REALITY_BACKUPS" <<'PY' 2>/dev/null
import glob, os, re, shutil, sqlite3, sys, time
db, sdir, mode, bdir = sys.argv[1:5]
try:
    c = sqlite3.connect(f"file:{db}?mode=ro", uri=True, timeout=3)
    s = {k: str(v or "").strip() for k, v in c.execute("select key, value from settings")}
except Exception as exc:
    print(f"DIM cannot read x-ui settings: {exc}")
    sys.exit(0)
LOOP = ("127.0.0.1", "localhost", "::1")
parts = [("panel", s.get("webPort") or "2053", s.get("webListen", ""), s.get("webCertFile", ""))]
if s.get("subEnable", "true") == "true":
    parts.append(("subscription", s.get("subPort") or "2096", s.get("subListen", ""), s.get("subCertFile", "")))
KEYS = {"panel": ("webListen", "webCertFile", "webKeyFile"),
        "subscription": ("subListen", "subCertFile", "subKeyFile")}
todo = {}           # x-ui setting -> new value (fix mode)
found = False
for what, port, listen, cert in parts:
    # every site (and route) that proxies to this port
    uses = []
    for f in sorted(glob.glob(os.path.join(sdir, "*.caddy"))):
        t = open(f).read()
        for m in re.finditer(r"reverse_proxy\s+(?:/\S+\s+)?((?:https?://)?(?:127\.0\.0\.1|localhost):" + port + r")\b", t):
            uses.append((os.path.basename(f)[:-6], m.group(1)))
    if not uses:
        continue
    found = True
    names = ", ".join(sorted({d for d, _ in uses}))
    if listen not in LOOP:
        todo[KEYS[what][0]] = "127.0.0.1"
        print(f"WARN x-ui {what} (:{port}) listens on {listen or 'every address'} - reachable around Caddy")
        print(f"FIX smart-caddy xui fix  (or in x-ui settings: {what} Listen IP 127.0.0.1 - Caddy still reaches it)")
    tls = [b for _, b in uses if b.startswith("https://")]
    plain = [b for _, b in uses if not b.startswith("https://")]
    if cert and plain and not tls:
        todo[KEYS[what][1]] = todo[KEYS[what][2]] = ""
        print(f"WARN x-ui {what} (:{port}) has its own certificate (speaks HTTPS), but {names} proxies to it as plain HTTP - 502")
        print(f"FIX smart-caddy xui fix  (clears the {what} certificate fields in x-ui - Caddy does TLS)")
    elif not cert and tls:
        print(f"WARN x-ui {what} (:{port}) has no certificate (plain HTTP), but {names} proxies to it as https:// - 502")
        print(f"FIX Edit the site -> 'Fill in from x-ui' (backend {port}, no https://)")
    else:
        print(f"OK x-ui {what} (:{port}) behind {names}, {'HTTPS' if cert else 'plain HTTP'} on both sides")
    if what == "subscription":
        uri = s.get("subURI", "")
        sp = "/" + (s.get("subPath") or "/sub/").strip("/") + "/"
        doms = sorted({d for d, _ in uses})
        if not uri or not any(uri.rstrip("/") == f"https://{d}{sp}".rstrip("/") for d in doms):
            todo["subURI"] = f"https://{doms[0]}{sp}"
        if not uri:
            print(f"WARN x-ui Sub URI is empty - sub links carry the inner port :{port}, which only Caddy can reach")
            print(f"FIX smart-caddy xui fix  (or x-ui settings -> Subscription -> Sub URI = https://{doms[0]}{sp})")
        elif not any(uri.rstrip("/") == f"https://{d}{sp}".rstrip("/") for d in doms):
            print(f"WARN x-ui Sub URI is {uri} - expected https://{doms[0]}{sp}")
            print(f"FIX smart-caddy xui fix  (or x-ui settings -> Subscription -> Sub URI = https://{doms[0]}{sp})")
if not found:
    print("DIM (no site proxies to the x-ui panel or subscription)")
if mode == "fix" and todo:
    os.makedirs(bdir, exist_ok=True)
    dst = os.path.join(bdir, "x-ui.db." + time.strftime("%Y%m%d-%H%M%S"))
    shutil.copy2(db, dst)
    print(f"BACKUP {dst}")
    w = sqlite3.connect(db, timeout=10)
    for k, v in todo.items():
        if w.execute("update settings set value=? where key=?", (v, k)).rowcount == 0:
            w.execute("insert into settings (key, value) values (?, ?)", (k, v))
        print(f"SET {k} = {v or '(empty)'}")
    w.commit()
    print("RESTART")
elif mode == "fix":
    print("OK nothing to change in x-ui")
PY
)
	if [[ $restart -eq 1 ]]; then
		if systemctl restart x-ui 2>/dev/null; then ok "x-ui restarted with the new settings"
		else warn "could not restart x-ui - restart it so the settings take effect"; fi
	fi
}

# real_ip_fix <global|site> <file> - print the updated text (unchanged if nothing to do)
real_ip_fix() {
	python3 - "$1" "$2" "$CF_RANGES $FASTLY_RANGES" <<'PY'
import re, sys
kind, path, cf = sys.argv[1], sys.argv[2], sys.argv[3]
lines = open(path).read().split("\n")
CF = ["# Cloudflare & Fastly edges: take the real visitor IP from CF-Connecting-IP / Fastly-Client-IP",
      "trusted_proxies static " + cf, "client_ip_headers CF-Connecting-IP Fastly-Client-IP"]

def depth(s):
    s = re.sub(r'"[^"]*"', "", s.split("#", 1)[0])
    return s.count("{") - s.count("}")

if kind == "global":
    # the global options block is the first top-level "{" line
    start = next((i for i, l in enumerate(lines) if l.strip() == "{"), None)
    if start is None or any(l.strip() and not l.lstrip().startswith("#") for l in lines[:start]):
        lines = ["{", "}", ""] + lines
        start = 0
    d, end, blocks = 1, None, []
    i = start + 1
    while i < len(lines):
        m = re.match(r"\s*servers(\s+(\S+))?\s*\{\s*$", lines[i])
        if d == 1 and m:
            bd, j = 1, i + 1
            while j < len(lines) and bd > 0:
                bd += depth(lines[j]); j += 1
            blocks.append((i, j - 1, m.group(2) or ""))
            i = j; continue
        d += depth(lines[i])
        if d <= 0:
            end = i; break
        i += 1
    if end is None:
        print("\n".join(lines), end=""); sys.exit(0)
    # bottom-up, so earlier indexes stay valid
    if not any(addr == "" for _, _, addr in blocks):
        # catch-all for every other listener; it has to be the last servers block
        lines[end:end] = ["\tservers {"] + ["\t\t" + c for c in CF] + ["\t}"]
    for a, b, addr in reversed(blocks):
        if addr.startswith(("127.", "localhost", "[::1]")):
            continue          # loopback (behind Xray): the visitor comes in via PROXY protocol
        body = "\n".join(lines[a:b])
        if "trusted_proxies" in body or "client_ip_headers" in body:
            # Upgrade older Smart-Caddy Cloudflare-only blocks to include Fastly ranges + Fastly-Client-IP
            if "CF-Connecting-IP" in body and "Fastly-Client-IP" not in body:
                for k in range(a, b):
                    if lines[k].lstrip().startswith("# Cloudflare edges:"):
                        lines[k] = "\t\t" + CF[0]
                    elif lines[k].lstrip().startswith("trusted_proxies static "):
                        lines[k] = "\t\t" + CF[1]
                    elif lines[k].lstrip().startswith("client_ip_headers "):
                        lines[k] = "\t\t" + CF[2]
            continue
        lines[b:b] = ["\t\t" + c for c in CF]
    print("\n".join(lines), end="")
    sys.exit(0)

# site file
out = []
for l in lines:
    if re.match(r"\s*header_up\s+X-Forwarded-Port\s+\{server_port\}\s*$", l):
        continue              # not a Caddy placeholder - it went out literally
    out.append(l.replace("header_up X-Real-IP {remote_host}", "header_up X-Real-IP {client_ip}"))
lines, out = out, []
for i, l in enumerate(lines):
    out.append(l)
    m = re.match(r"(\s*)header_up\s+X-Real-IP\s+\{client_ip\}\s*$", l)
    if not m:
        continue
    # same reverse_proxy block: up to its closing brace
    j, d, has = i + 1, 1, False
    while j < len(lines) and d > 0:
        if re.match(r"\s*header_up\s+X-Forwarded-For\b", lines[j]): has = True
        d += depth(lines[j]); j += 1
    k = i - 1
    while k >= 0 and not re.match(r"\s*reverse_proxy\b", lines[k]):
        if re.match(r"\s*header_up\s+X-Forwarded-For\b", lines[k]): has = True
        k -= 1
    if not has:
        out.append(m.group(1) + "header_up X-Forwarded-For {client_ip}")
print("\n".join(out), end="")
PY
}

# ensure_real_ip [quiet] - sets REALIP_CHANGED=1 when a file was edited
REALIP_CHANGED=0
ensure_real_ip() {
	REALIP_CHANGED=0
	[[ -f "$CADDYFILE" ]] && have python3 || return 0
	local quiet="${1:-}" f kind tmp n=0
	for f in "$CADDYFILE" "$SITES_DIR"/*.caddy; do
		[[ -f "$f" ]] || continue
		kind=site; [[ "$f" == "$CADDYFILE" ]] && kind=global
		tmp="$(mktemp)"
		# split/join keeps the text byte for byte when nothing needs changing
		if ! real_ip_fix "$kind" "$f" > "$tmp" 2>/dev/null || [[ ! -s "$tmp" ]] \
		   || cmp -s "$f" "$tmp"; then
			rm -f "$tmp"; continue
		fi
		[[ " ${_rb_old[*]:-} " == *" $f|"* ]] || stage_edit "$f"
		write_inplace "$f" "$tmp"
		n=$((n+1))
	done
	if [[ $n -gt 0 ]]; then
		REALIP_CHANGED=1
		[[ -n "$quiet" ]] || ok "real visitor IP behind Cloudflare: $n file(s) updated"
	fi
	return 0
}

cmd_add() {
	need_root add
	local domain="${1:-}" target="${2:-}"
	local host_header="" cert_mode="auto" dns_check=1
	local paths="" insecure=0 nobuffer=0 preset="" wizard=0 strict_path=0 no_open=0 open_name=""
	local behind_xray=0 listen_port="" replace=0 routes=() extra_file="" site_name=""
	local aliases="" no_encode=0 blocks_file=""
	local -A route_labels=() route_rewrites=()

	# No arguments at all -> walk the user through it.
	if [[ -z "$domain" ]]; then
		wizard=1
		hdr "Add a site"
		[[ -n "$FRONT_IP" ]] && dim "This server answers on $FRONT_IP"
		echo
		while :; do
			prompt domain "Domain (e.g. panel.example.com)"
			[[ -z "$domain" ]] && die "cancelled"
			valid_domain "$domain" && break
			warn "'$domain' is not a valid domain - try again"
		done
		dim "Backend can be any of:"
		dim "  54321                    a port on this machine"
		dim "  https://127.0.0.1:27389  a local app that serves TLS itself"
		dim "  /var/www/mysite          a directory of files to serve"
		dim "  example.com              proxy through to another site"
		dim "  redirect:https://x.com   just send visitors elsewhere"
		while :; do
			prompt target "Backend"
			[[ -z "$target" ]] && die "cancelled"
			classify_target "$target" >/dev/null && break
			warn "'$target' is not something I recognise - try again"
		done
		dim "Some panels live under a secret path, e.g. /5wSobQvUFuNy4zBUcc."
		dim "Leave blank to serve the whole domain."
		prompt paths "Path prefix" ""
		dim "Routers and modem UIs usually need Host forced to 127.0.0.1."
		prompt host_header "Force Host header (blank for none)" ""
		if ask "  Is this an admin panel (x-ui, marzban, hiddify, ...)?" y; then
			preset="panel"
		fi
		echo
	else
		shift 2 2>/dev/null || shift $#
	fi

	while [[ $# -gt 0 ]]; do
		case "$1" in
			--path)         paths="${paths:+$paths,}${2:?}"; shift 2 ;;
			--strict-path)  strict_path=1;         shift ;;
			--route)        routes+=("${2:?}");    shift 2 ;;
			--route-label)  local _rl="${2:?}"; route_labels["${_rl%%=*}"]="$(printf '%s' "${_rl#*=}" | tr -d '\000-\037|')"; shift 2 ;;
			--route-rewrite) local _rr="${2:?}"; route_rewrites["${_rr%%=*}"]="$(printf '%s' "${_rr#*=}" | tr -d '\000-\037 ')"; shift 2 ;;
			--extra-file)   extra_file="${2:?}";   shift 2 ;;
			--alias)        aliases="${aliases:+$aliases,}${2:?}"; shift 2 ;;
			--no-encode)    no_encode=1;           shift ;;
			--no-open)      no_open=1;             shift ;;
			--open-name)    open_name="$(printf '%s' "${2-}" | tr -d '\000-\037|')"; shift 2 ;;
			--blocks-file)  blocks_file="${2:?}";  shift 2 ;;
			--name)         site_name="${2-}";     shift 2 ;;
			--replace)      replace=1;             shift ;;
			--behind-xray)  behind_xray=1;         shift ;;
			--listen-port)  listen_port="${2:?}";  shift 2 ;;
			--host-header)  host_header="${2:?}";  shift 2 ;;
			--insecure)     insecure=1;            shift ;;
			--no-buffer)    nobuffer=1;            shift ;;
			--panel)        preset="panel";        shift ;;
			--auto-cert)    cert_mode="acme";      shift ;;
			--dns-cloudflare) cert_mode="cfdns";   shift ;;
			--certbot)      cert_mode="certbot";   shift ;;
			--self-signed)  cert_mode="internal";  shift ;;
			--no-tls)       cert_mode="none";      shift ;;
			--no-dns-check) dns_check=0;           shift ;;
			--yes|-y)       ASSUME_YES=1;          shift ;;
			*) die "unknown option: $1" ;;
		esac
	done

	# --panel: what admin panels (x-ui, 3x-ui, marzban, hiddify...) normally need
	if [[ "$preset" == "panel" ]]; then
		insecure=1
		nobuffer=1
	fi

	valid_domain "$domain" || die "invalid domain: $domain"
	[[ -z "$extra_file" || -r "$extra_file" ]] || die "cannot read $extra_file"
	[[ -z "$blocks_file" || -r "$blocks_file" ]] || die "cannot read $blocks_file"
	# --alias: more names on the same site block (www.example.com ...)
	local a alias_list=()
	IFS=',' read -ra alias_list <<< "${aliases// /}"
	aliases=""
	for a in ${alias_list[@]+"${alias_list[@]}"}; do
		[[ -z "$a" || "${a,,}" == "${domain,,}" ]] && continue
		valid_domain "$a" || die "invalid --alias: $a"
		[[ ",$aliases," == *",$a,"* ]] || aliases="${aliases:+$aliases,}$a"
	done
	[[ -n "$aliases" && $behind_xray -eq 1 ]] && die "--alias does not work with --behind-xray (one name per fallback listener)"
	local names="$domain${aliases:+, ${aliases//,/, }}"
	# a label for people (panel link, sub, modem...): one line (the panel keeps it to 60 characters)
	site_name="$(printf '%s' "$site_name" | tr -d '\000-\037')"
	local tinfo tkind
	# "none": no main backend - the extra lines (--extra-file) serve the site
	if [[ "$target" == none ]]; then
		[[ -n "$extra_file" ]] || die "backend 'none' needs --extra-file"
		tinfo="none none"
	else
	tinfo="$(classify_target "$target")" \
		|| die "don't know what to do with backend '$target'
       expected a port, host:port, https://host:port, a directory path,
       another domain, redirect:<url> or respond:<code>"
	fi
	tkind="${tinfo%% *}"; target="${tinfo#* }"
	# a panel's base path typed as its backend would serve an empty folder
	[[ "$preset" == panel && "$tkind" == files && ! -d "$target" ]] && die "an admin panel needs its port as the backend (e.g. 2053), not '$target'
       the panel's base path goes in --path"
	if [[ -f "$(site_file "$domain")" && $replace -eq 0 ]]; then
		die "$domain already exists. Remove it first: $SELF_NAME del $domain  (or pass --replace)"
	fi
	# Editing a site behind Xray must keep its loopback port, or the fallback
	# row already saved in x-ui would point at nothing.
	if [[ $replace -eq 1 && $behind_xray -eq 1 && -z "$listen_port" && -f "$(site_file "$domain")" ]]; then
		listen_port=$(grep -oP '^http://[^:]+:\K[0-9]+' "$(site_file "$domain")" | head -1 || true)
	fi

	# --route [ws|web|h2c[,open|,inb]:]PATH=TARGET: send one path to a different backend.
	# The optional type/role is only remembered (in the route comment) for the panel.
	local r rpath rtarget rinfo rkind route_specs=() route_kinds=()
	for r in ${routes[@]+"${routes[@]}"}; do
		rkind=""
		if [[ "$r" =~ ^((ws|web|h2c)(,(open|inb))?): ]]; then rkind="${BASH_REMATCH[1]}"; r="${r#*:}"; fi
		rpath="${r%%=*}"; rtarget="${r#*=}"
		[[ "$r" == *=* && "$rpath" =~ ^/[A-Za-z0-9._~/*-]*$ ]] \
			|| die "invalid --route '$r'  (expected /path=backend, e.g. /dns-query/*=8000)"
		rinfo="$(classify_target "$rtarget")" || die "don't know what to do with route backend '$rtarget'"
		route_specs+=("$rpath ${rinfo}")
		route_kinds+=("$rkind")
	done
	mkdir -p "$SITES_DIR"
	grep -qF "$SITES_DIR" "$CADDYFILE" || die "import line missing. Run: $SELF_NAME install"

	hdr "Pre-flight checks"

	if [[ $dns_check -eq 1 ]] && have dig; then
		local r; r=$(dig +short "$domain" @1.1.1.1 2>/dev/null | grep -E '^[0-9.]+$' | head -1) || true
		if [[ -z "$r" ]]; then
			warn "no A record found for $domain"
			ask "Continue anyway?" n || exit 1
		elif [[ -n "$FRONT_IP" && "$r" != "$FRONT_IP" ]]; then
			warn "$domain -> $r  but Caddy listens on $FRONT_IP"
			dim "Point the A record at $FRONT_IP or no traffic (and no cert) will arrive."
			ask "Write the config anyway?" n || exit 1
		else
			ok "DNS -> $r"
		fi
	fi

	local hp="" th="" tp=""
	if [[ "$tkind" == none ]]; then
		ok "no main backend - the extra lines serve the site"
	elif [[ "$tkind" == files ]]; then
		if [[ -d "$target" ]]; then
			ok "serving files from $target"
		else
			warn "$target is not a directory"
			ask "Create it?" y && { mkdir -p "$target"; ok "created $target"; }
		fi
	elif [[ "$tkind" == redirect ]]; then
		ok "visitors will be redirected to $target"
	elif [[ "$tkind" == respond ]]; then
		ok "answered with HTTP $target"
	elif target_is_remote "$target"; then
		hp="$(target_hostport "$target")"; th="${hp%:*}"
		ok "remote site: $target"
		dim "Host will be sent as $th so their vhost matches"
	else
		hp="$(target_hostport "$target")"; th="${hp%:*}"; tp="${hp##*:}"
		if have nc && ! nc -z -w2 "$th" "$tp" 2>/dev/null; then
			warn "$hp is not answering right now - config will be written anyway"
		else
			ok "backend $hp is reachable"
		fi
	fi

	# A backend that speaks TLS on a plain-http target is the most common 502 cause.
	if [[ "$tkind" == proxy ]] && have curl && [[ "$target" != https://* && "$target" != h2c://* ]] \
	   && ! target_is_remote "$target"; then
		if curl -sk --max-time 3 "https://$hp/" -o /dev/null 2>/dev/null \
		   && ! curl -s --max-time 3 "http://$hp/" -o /dev/null 2>/dev/null; then
			warn "$hp appears to speak HTTPS, not HTTP"
			dim "use  https://$hp  as the target (add --insecure for a self-signed cert)"
			ask "Switch the target to https://$hp automatically?" y && {
				target="https://$hp"; insecure=1; ok "target set to $target --insecure"
			}
		fi
	fi

	local front_port; front_port="$(caddy_front_port)"
	if [[ -n "$front_port" && $behind_xray -eq 0 ]]; then
		ok "Caddy sits behind a front proxy on :443 - this site is served on 127.0.0.1:${front_port}"
	fi

	if [[ $behind_xray -eq 1 ]]; then
		cert_mode="none"          # Xray holds the certificate, not us
		dns_check=0               # nothing of ours is reachable from outside
		if [[ -z "$listen_port" ]]; then
			listen_port="$(pick_free_port)" \
				|| die "no free loopback port in 8081-8199; pass --listen-port"
			ok "picked free loopback port $listen_port"
		fi
		[[ "$listen_port" =~ ^[0-9]+$ ]] || die "invalid --listen-port: $listen_port"
	fi

	# auto keeps whatever an edited site already used; for a new one it reuses
	# a certificate that is already on disk rather than issuing another
	[[ "$cert_mode" == auto && $replace -eq 1 ]] && site_uses_cf "$domain" && cert_mode="cfdns"
	[[ "$cert_mode" == cfdns ]] && cf_require "$domain"
	local tls_block="" kind; kind="$(cert_kind "$domain")"
	[[ "$kind" == none || "$kind" == internal ]] && kind="$(stored_cert_kind "$domain")"
	case "$cert_mode" in
		none)     info "plain HTTP, no TLS" ;;
		internal) tls_block=$'\ttls internal'; info "internal Caddy cert (browsers will warn)" ;;
		acme)
			if caddy_has_cert "$domain"; then ok "Caddy already holds a certificate - it renews it by itself"
			else info "Caddy will get a certificate from Let's Encrypt and renew it by itself"; fi ;;
		cfdns)
			tls_block="$CF_TLS_BLOCK"
			if caddy_has_cert "$domain"; then ok "Caddy already holds a certificate - it renews it through Cloudflare DNS"
			else info "Caddy will get the certificate through Cloudflare DNS - :80/:443 do not have to be reachable"; fi ;;
		certbot)
			[[ -f "$(certbot_cert "$domain")" ]] \
				|| die "no certbot certificate for $domain in $LE_LIVE - use --auto-cert to let Caddy get one"
			tls_block=$'\ttls '"$(certbot_cert "$domain") $(certbot_key "$domain")"
			ok "using the certbot certificate"
			certbot_renew_ok "$domain" || {
				warn "certbot cannot renew this certificate on this machine"
				dim "it will expire on $(openssl x509 -in "$(certbot_cert "$domain")" -noout -enddate 2>/dev/null | cut -d= -f2)"
				dim "let Caddy handle it instead: --auto-cert"; } ;;
		auto)
			case "$kind" in
				certbot)
					tls_block=$'\ttls '"$(certbot_cert "$domain") $(certbot_key "$domain")"
					ok "certificate already exists (certbot) - reusing it, no new issuance"
					dim "expires: $(cert_expiry "$domain")" ;;
				caddy)
					ok "certificate already exists (Caddy's own store) - not re-issuing"
					dim "expires: $(cert_expiry "$domain")" ;;
				none)
					info "no certificate yet - Caddy will obtain one right after reload" ;;
			esac ;;
	esac

	# --- render the reverse_proxy block at a given indent level ---------------
	render_proxy() {
		local ind="$1" target="${2:-$target}" hh="$host_header"
		if [[ -z "$hh" ]]; then
			if target_is_remote "$target"; then
				hh="$(target_hostport "$target")"; hh="${hh%:*}"
			else
				hh='{host}'
			fi
		fi
		printf '%sreverse_proxy %s {\n' "$ind" "$target"
		if [[ "$target" == https://* ]]; then
			printf '%s\ttransport http {\n' "$ind"
			[[ $insecure -eq 1 ]] && printf '%s\t\ttls_insecure_skip_verify\n' "$ind"
			# Caddy defaults to "versions 1.1 2" and a TLS backend can negotiate
			# HTTP/2 over ALPN. HTTP/2 has no Upgrade mechanism, so WebSocket
			# handshakes silently fail - which is how live traffic/speed panels
			# end up permanently blank while the rest of the app works.
			printf '%s\t\tversions 1.1\n' "$ind"
			printf '%s\t}\n'               "$ind"
		fi
		printf '%s\theader_up Host %s\n'               "$ind" "$hh"
		# {client_ip} = the visitor, also behind Cloudflare (see ensure_real_ip).
		# Both headers carry it: 3x-ui ignores them when they disagree.
		printf '%s\theader_up X-Real-IP {client_ip}\n'        "$ind"
		printf '%s\theader_up X-Forwarded-For {client_ip}\n'  "$ind"
		printf '%s\theader_up X-Forwarded-Proto {scheme}\n'   "$ind"
		if [[ "$target" == h2c://* ]]; then
			# Xray XHTTP/gRPC: a long-lived stream, never hold it in a buffer
			printf '%s\tflush_interval -1\n' "$ind"
		elif [[ $nobuffer -eq 1 ]]; then
			printf '%s\n%s\t# stream responses straight through - needed for live\n' "" "$ind"
			printf '%s\t# stats, SSE and log tails, which otherwise sit in a buffer\n' "$ind"
			printf '%s\tflush_interval -1\n' "$ind"
		fi
		printf '%s}\n' "$ind"
	}

	if [[ $behind_xray -eq 1 ]]; then
		ensure_global_server_block "127.0.0.1:${listen_port}"
	fi

	render_body() {
		local ind="$1" tkind="${2:-$tkind}" target="${3:-$target}"
		case "$tkind" in
			files)
				printf '%sroot * %s\n'  "$ind" "$target"
				printf '%sfile_server\n' "$ind"
				;;
			redirect)
				# temporary (302): browsers cache a 301 for good, so a later
				# change of the target would never reach anyone who saw the old one
				printf '%sredir %s{uri}\n' "$ind" "${target%/}"
				;;
			respond) printf '%srespond %s\n' "$ind" "$target" ;;
			none) ;;
			*) render_proxy "$ind" "$target" ;;
		esac
	}

	if [[ -n "$host_header" && "$preset" == panel ]]; then
		warn "forcing the Host header on an admin panel usually breaks it"
		dim "Panels check the websocket's Origin against the Host they receive."
		dim "Sending Host: $host_header while the browser sends"
		dim "Origin: https://$domain makes that check fail, the websocket is"
		dim "refused, and live traffic/speed columns stay empty forever."
		dim "Leave the Host header blank unless this is a router or modem UI."
		ask "Drop the Host header?" y && { host_header=""; ok "Host header removed"; }
	fi

	render_main() {
		[[ "$tkind" == none ]] && return 0
		if [[ ${#route_specs[@]} -gt 0 ]]; then
			echo -e "\t# everything else"
			echo -e "\thandle {"
			render_body $'\t\t'
			echo -e "\t}"
		else
			render_body $'\t'
		fi
	}

	local f; f="$(site_file "$domain")"
	# --replace edits in place: back the old file up so a rejected config
	# rolls back to exactly what was there, with no moment of downtime.
	if [[ -f "$f" ]]; then stage_edit "$f"; else stage_new "$f"; fi
	# the Xray fallback listener keeps its port (Xray points at it); apply
	# rebuilds its content from the new site
	local fb_keep=""
	[[ -f "$f" ]] && fb_keep="$(sed -n "/^${SNIFB_BEGIN}\$/,/^${SNIFB_END}\$/p" "$f")"
	{
		[[ -n "$site_name" ]] && echo "# name: $site_name"
		if [[ $behind_xray -eq 1 ]]; then
			echo "# behind an Xray fallback: Xray terminates TLS on :443 and forwards"
			echo "# the decrypted stream here, so this listener is plain HTTP on"
			echo "# loopback. The PROXY protocol header and h2c are handled by the"
			echo "# matching 'servers 127.0.0.1:${listen_port}' block in the Caddyfile."
			echo "http://${domain}:${listen_port} {"
			echo -e "\tbind 127.0.0.1"
		elif [[ "$cert_mode" == "none" ]]; then
			echo "http://${names//, /, http://} {"
			bind_line
		else
			echo "$names {"
			bind_line
		fi
		# compression buffers the response, which stalls an Xray stream;
		# --no-encode for checkers that read the raw HTML (e.g. Enamad)
		[[ $no_encode -eq 1 || " ${route_specs[*]-} " == *" h2c://"* || "$target" == h2c://* ]] || echo -e "\tencode zstd gzip"
		[[ $no_open -eq 1 ]] && echo -e "\t# openable: 0"
		[[ -n "$open_name" ]] && echo -e "\t# openable-name: ${open_name:0:40}"
		[[ -n "$tls_block" ]] && echo "$tls_block"

		if [[ -n "$extra_file" && -s "$extra_file" ]]; then
			# lines the form does not know, kept exactly as they were
			echo
			echo -e "\t# extra lines (kept as they are)"
			sed -e 's/[[:space:]]*$//' -e '/./s/^/\t/' "$extra_file"
			echo -e "\t# end of extra lines"
		fi

		local rs ri=0
		for rs in ${route_specs[@]+"${route_specs[@]}"}; do
			# "<path> <kind> <target>"
			local rpath_only="${rs%% *}" rlbl="" rmeta="${route_kinds[$ri]}"
			[[ -n "${route_labels[$rpath_only]+x}" ]] && rlbl="${route_labels[$rpath_only]}"
			[[ -n "$rlbl" && -z "$rmeta" ]] && rmeta="web"
			echo
			echo -e "\t# route: ${rpath_only}${rmeta:+ (${rmeta})}${rlbl:+ | ${rlbl}}"
			ri=$((ri+1))
			printf '\thandle %s {\n' "${rs%% *}"
			if [[ -n "${route_rewrites[$rpath_only]+x}" && -n "${route_rewrites[$rpath_only]}" ]]; then
				local _rfrom="${rpath_only%\*}"
				printf '\t\turi replace %s %s\n' "$_rfrom" "${route_rewrites[$rpath_only]}"
			fi
			rs="${rs#* }"
			render_body $'\t\t' "${rs%% *}" "${rs#* }"
			echo -e "\t}"
		done

		if [[ -n "$paths" && $strict_path -eq 1 ]]; then
			# Match the bare prefix and everything under it, and refuse the rest.
			local matcher="" p parr
			IFS=',' read -ra parr <<< "$paths"
			for p in "${parr[@]}"; do
				p="$(clean_path "$p")"
				matcher+=" $p $p/*"
			done
			echo
			echo -e "\t@app path${matcher}"
			echo -e "\thandle @app {"
			render_body $'\t\t'
			echo -e "\t}"
			echo
			echo -e "\t# --strict-path: everything outside the prefix is refused."
			echo -e "\t# Apps that open a websocket or load assets from the site"
			echo -e "\t# root will break here - live stats are the usual casualty."
			echo -e "\thandle {"
			echo -e "\t\trespond 404"
			echo -e "\t}"
		elif [[ -n "$paths" ]]; then
			# Recorded, not enforced. Panels routinely open their websocket
			# outside their own base path, so matching on the prefix silently
			# kills live stats while the rest of the app looks fine. The app
			# already 404s its own root; use --strict-path to enforce anyway.
			echo
			echo -e "\t# app base path: ${paths//,/ }"
			render_main
		else
			echo
			render_main
		fi
		echo "}"
		# the kept blocks may hold this site's own http:// side (e.g. one file
		# served on plain http for a checker) - then no second redirect block
		local own_http=0 n
		if [[ -n "$blocks_file" && -s "$blocks_file" ]]; then
			for n in ${names//,/ }; do
				grep -qiE "^[^#]*http://${n//./\\.}([,: {]|\$)" "$blocks_file" && own_http=1
			done
		fi
		if [[ -n "$front_port" && $behind_xray -eq 0 && "$cert_mode" != none && $own_http -eq 0 ]] && caddy_redirects_off; then
			redirect_block "${names//, /, http://}"
		fi
		if [[ -n "$blocks_file" && -s "$blocks_file" ]]; then
			# other blocks of this file the form does not edit, kept as they were
			echo
			sed -e 's/[[:space:]]*$//' "$blocks_file"
		fi
		[[ -n "$fb_keep" && $behind_xray -eq 0 ]] && printf '\n%s\n' "$fb_keep"
	} > "$f"
	unset -f render_proxy render_body render_main
	chown "root:$(caddy_group)" "$f" 2>/dev/null || true
	chmod 0644 "$f"

	if [[ -n "$paths" && $strict_path -eq 1 ]]; then
		warn "--strict-path refuses every request outside $paths"
		dim "If the app opens a websocket or loads assets from the site root,"
		dim "that traffic is now blocked. Live traffic/speed panels are the"
		dim "usual casualty. Drop --strict-path if something goes blank."
	fi

	hdr "Applying"
	apply
	# before waiting for a certificate: Let's Encrypt can only reach this
	# name once the front proxy hands it to Caddy
	[[ $behind_xray -eq 0 ]] && front_register "$domain"
	for a in ${aliases//,/ }; do front_register "$a"; done

	if { [[ "$cert_mode" == "auto" && "$kind" == "none" ]]; } \
	   || { [[ "$cert_mode" == "acme" || "$cert_mode" == "cfdns" ]] && ! caddy_has_cert "$domain"; }; then
		if wait_cert "$domain"; then
			ok "certificate issued, expires: $(cert_expiry "$domain")"
		elif [[ "$cert_mode" == "cfdns" ]]; then
			warn "not issued yet - Cloudflare DNS checks can take a few minutes"
			dim "check: journalctl -u caddy -n 40 --no-pager | grep -iE 'acme|cloudflare'"
		elif cf_fallback "$domain"; then
			ok "certificate issued through Cloudflare DNS, expires: $(cert_expiry "$domain")"
		else
			warn "not issued yet - usually means port 80 is not reachable for this domain"
			[[ -z "$(cf_token)" ]] && dim "a Cloudflare API token lets Caddy get it through DNS instead: $SELF_NAME cloudflare token"
			dim "check: journalctl -u caddy -n 40 --no-pager | grep -i acme"
		fi
	fi

	if [[ $behind_xray -eq 1 ]]; then
		hdr "Done - one step left, in Xray"
		ok "listening on 127.0.0.1:${listen_port} (plain HTTP, PROXY protocol v2)"
		echo
		dim "Xray owns :443 and will not send anything here until you add a"
		dim "fallback for this domain. In x-ui: edit the inbound on 443 ->"
		dim "Fallbacks -> Add fallback, then fill in:"
		echo
		printf '    %-6s %s\n' "SNI"  "$domain"
		printf '    %-6s %s\n' "ALPN" "(leave empty)"
		printf '    %-6s %s\n' "Path" "/"
		printf '    %-6s %s\n' "Dest" "127.0.0.1:${listen_port}"
		printf '    %-6s %s\n' "xver" "2"
		echo
		dim "Leave ALPN empty unless you know the inbound advertises h2 - an"
		dim "'alpn h2' fallback that the inbound never negotiates simply never"
		dim "matches, and the domain looks dead for no visible reason."
		echo
		warn "The certificate for $domain must be on the Xray inbound, not here."
		dim "Xray terminates TLS; this listener never sees a handshake."

		local dests; dests="$(xray_fallback_dests)"
		if [[ -n "$dests" ]]; then
			if grep -qx "$listen_port" <<<"$dests"; then
				echo
				ok "an Xray fallback already points at :${listen_port} - nothing to do"
			else
				echo
				dim "Xray currently falls back to ports: $(tr '\n' ' ' <<<"$dests")"
			fi
		fi
		[[ -n "$host_header" ]] && dim "Host header forced to: $host_header"
		dim "file: $f"
		return 0
	fi

	hdr "Done"
	local scheme="https"; [[ "$cert_mode" == "none" ]] && scheme="http"
	if [[ -n "$paths" ]]; then
		local p parr
		IFS=',' read -ra parr <<< "$paths"
		for p in "${parr[@]}"; do
			ok "${scheme}://${domain}$(clean_path "$p")/  ->  ${target}"
		done
		dim "every other path on this domain returns 404"
	else
		ok "${scheme}://${domain}  ->  ${target}"
	fi
	[[ -n "$host_header" ]] && dim "Host header forced to: $host_header"
	[[ $insecure  -eq 1 ]] && dim "upstream TLS verification disabled"
	[[ $nobuffer  -eq 1 ]] && dim "response buffering off (live stats will update)"
	dim "file: $f"
}

# Can certbot renew this certificate here? Its standalone mode needs :80 free
# and its nginx mode needs nginx - neither holds once Caddy runs the show.
certbot_renew_ok() {
	local conf="/etc/letsencrypt/renewal/$1.conf" auth
	[[ -r "$conf" ]] || return 1
	auth=$(grep -oP '^\s*authenticator\s*=\s*\K\S+' "$conf" | head -1 || true)
	case "$auth" in
		standalone) [[ -z "$(port_owner 80)" ]] ;;
		nginx)      have nginx && systemctl is-active --quiet nginx ;;
		apache)     have apache2 || have httpd ;;
		*)          return 0 ;;   # webroot, dns-*: assume whoever set it up knows
	esac
}

# cert <domain> caddy - hand a site's certificate over to Caddy, which issues
# and renews it itself. Drops the 'tls <file> <file>' line; nothing is deleted.
cmd_cert() {
	need_root cert
	local domain="${1:-}" to="${2:-}"
	local use="usage: $SELF_NAME cert <domain> caddy|cloudflare|http"
	valid_domain "$domain" || die "$use"
	[[ "$to" =~ ^(caddy|cloudflare|http)$ ]] || die "$use"
	local f; f="$(site_file "$domain")"
	[[ -f "$f" ]] || die "$domain not found in $SITES_DIR"
	if [[ "$to" != caddy ]]; then
		cert_method "$domain" "$to"
		return
	fi
	if ! grep -qE '^\s*tls\s+/' "$f"; then
		ok "$domain already uses Caddy's own certificate handling"
		return 0
	fi
	hdr "Handing $domain's certificate to Caddy"
	local tmp; tmp="$(mktemp)"
	grep -vE '^\s*tls\s+/' "$f" > "$tmp"
	stage_edit "$f"
	write_inplace "$f" "$tmp"
	apply
	if ! caddy_has_cert "$domain"; then
		printf '%s[info]%s waiting for certificate issuance' "$C_INF" "$C_OFF"
		local i
		for i in $(seq 1 30); do
			caddy_has_cert "$domain" && break
			printf '.'; sleep 2
		done
		printf '\n'
	fi
	if caddy_has_cert "$domain"; then
		ok "Caddy holds the certificate, expires: $(cert_expiry "$domain")"
		dim "it renews it by itself; the old certbot files were left untouched"
	else
		warn "not issued yet - usually means port 80 is not reachable for this domain"
		dim "check: journalctl -u caddy -n 40 --no-pager | grep -i acme"
	fi
}

# renew <domain> - fetch a fresh certificate now instead of waiting for Caddy's
# own renewal at ~30 days left. Caddy keeps certificates in memory across
# reloads, so this needs a restart; the current certificate is set aside first
# and put back if no new one arrives, so the site never ends up without one.
cmd_renew() {
	need_root renew
	local domain="${1:-}"
	valid_domain "$domain" || die "usage: $SELF_NAME renew <domain>"
	[[ -f "$(site_file "$domain")" ]] || die "$domain not found in $SITES_DIR"
	local kind; kind="$(cert_kind "$domain")"
	case "$kind" in
		caddy) ;;
		certbot) die "$domain uses a certbot certificate. Let Caddy manage it first: $SELF_NAME cert $domain caddy" ;;
		*) die "$domain has no certificate managed by Caddy (it is: $kind)" ;;
	esac

	local dir old bak
	dir="$(caddy_cert_dir "$domain")"
	old="$(cert_expiry "$domain")"
	bak="$(dirname "$dir")/.${domain}.renew-$(date +%s)"
	hdr "Renewing $domain"
	dim "current certificate expires: $old"

	mv "$dir" "$bak"
	info "restarting Caddy so it requests a new certificate (about a second of downtime)"
	if ! systemctl restart caddy; then
		mv "$bak" "$dir"; systemctl restart caddy || true
		die "Caddy did not restart - the previous certificate is back in place"
	fi

	printf '%s[info]%s waiting for the new certificate' "$C_INF" "$C_OFF"
	local i
	for i in $(seq 1 45); do
		caddy_has_cert "$domain" && break
		printf '.'; sleep 2
	done
	printf '\n'

	if caddy_has_cert "$domain"; then
		rm -rf -- "$bak"
		ok "new certificate issued, expires: $(cert_expiry "$domain")"
		dim "Caddy keeps renewing it by itself from here on"
	else
		warn "no new certificate arrived - restoring the previous one"
		rm -rf -- "$dir"; mv "$bak" "$dir"
		systemctl restart caddy || true
		dim "check: journalctl -u caddy -n 40 --no-pager | grep -i acme"
		die "renewal failed - the previous certificate (expires $old) is back in place"
	fi
}

# =============================================================================
#  Cloudflare DNS-01
#
#  Let's Encrypt normally checks a name over :80/:443. That fails whenever
#  something else answers there for it - a front proxy passing the name
#  straight to Xray, a CDN-only port, a closed firewall. With a Cloudflare API
#  token Caddy proves ownership with a DNS TXT record instead and never needs
#  those ports. The token lives in a root-only file that systemd hands to
#  Caddy as CF_API_TOKEN; site files only carry {env.CF_API_TOKEN}.
# =============================================================================
CF_ENV="/etc/smart-caddy-cloudflare.env"
CF_DROPIN="/etc/systemd/system/caddy.service.d/smart-caddy-cloudflare.conf"
CF_MODULE="dns.providers.cloudflare"
CF_PKG="github.com/caddy-dns/cloudflare"
CF_TLS_BLOCK=$'\ttls {\n\t\tdns cloudflare {env.CF_API_TOKEN}\n\t\tresolvers 1.1.1.1 8.8.8.8\n\t}'

cf_module_ok() { caddy_has_module "$CF_MODULE"; }
cf_token()     { [[ -r "$CF_ENV" ]] && grep -oP '^CF_API_TOKEN=\K\S+' "$CF_ENV" | head -1 || true; }
site_uses_cf() { grep -qE '^\s*dns\s+cloudflare' "$(site_file "$1")" 2>/dev/null; }
cf_sites() {
	grep -lE '^\s*dns\s+cloudflare' "$SITES_DIR"/*.caddy 2>/dev/null \
		| xargs -r -n1 basename | sed 's/\.caddy$//' || true
}

# cf_api <token> <path> - GET from the Cloudflare API, JSON on stdout
cf_api() {
	curl -fsS --max-time 15 -H "Authorization: Bearer $1" "https://api.cloudflare.com/client/v4$2"
}

# cf_token_check <token> - 0 Cloudflare accepts it, 1 refuses it (deleted,
# expired, wrong), 2 could not ask (api.cloudflare.com unreachable)
cf_token_check() {
	local code
	code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 15 -H "Authorization: Bearer $1" \
		"https://api.cloudflare.com/client/v4/zones?per_page=1" 2>/dev/null)" || true
	[[ "$code" == 200 ]] && return 0
	[[ "$code" =~ ^4[0-9][0-9]$ ]] && return 1
	return 2
}

# cf_token_report - one ok/warn line about the saved token, for status and doctor
cf_token_report() {
	local tok; tok="$(cf_token)"
	if [[ -z "$tok" ]]; then
		warn "no API token - certificates through Cloudflare DNS cannot be issued or renewed"
		dim "fix: $SELF_NAME cloudflare token"; return
	fi
	local rc=0
	cf_token_check "$tok" || rc=$?
	case $rc in
		0) ok "API token (...${tok: -4}) works - Cloudflare accepts it" ;;
		1) warn "Cloudflare refuses the saved API token (...${tok: -4}) - deleted or expired; certificates through Cloudflare DNS cannot renew"
		   dim "fix: make a new token (Zone - DNS - Edit, Zone - Zone - Read) and run: $SELF_NAME cloudflare token" ;;
		*) warn "API token saved (...${tok: -4}), but api.cloudflare.com did not answer - could not check it" ;;
	esac
}

# The Cloudflare zone a name belongs to, if the token can see it:
# a.b.example.com -> b.example.com -> example.com
cf_zone_for() {
	local z="$1" tok="${2:-}"
	[[ -n "$tok" ]] || tok="$(cf_token)"
	[[ -n "$tok" ]] || return 1
	while :; do
		if cf_api "$tok" "/zones?name=$z" 2>/dev/null | grep -q '"count":[1-9]'; then
			echo "$z"; return 0
		fi
		[[ "$z" == *.*.* ]] || return 1
		z="${z#*.}"
	done
}

# Put the saved Caddy binary back. Caddy may be running from it, and a running
# binary cannot be written over ("Text file busy") - a rename replaces it.
caddy_bin_restore() {
	local bin="$1"
	cmp -s "$bin.smart-caddy.bak" "$bin" && return 0
	cp -p "$bin.smart-caddy.bak" "$bin.smart-caddy.new" && mv -f "$bin.smart-caddy.new" "$bin"
}

# Smart-Caddy's own Caddy build (standard + caddy-l4 + caddy-dns/cloudflare),
# files caddy-linux-<arch> + caddy-linux-<arch>.sha256 on a GitHub release.
CADDY_BUILD_URL="${SMART_CADDY_CADDY_URL:-https://github.com/Plus98ir/Smart-Caddy/releases/download/caddy-modules}"

# (output read whole first: grep -q stopping early would SIGPIPE caddy under pipefail)
caddy_has_module() { have caddy || return 1; local m; m="$(caddy list-modules 2>/dev/null)" || true; grep -qx "$1" <<<"$m"; }

# The non-standard modules a Caddy binary has (one per line).
caddy_extra_modules() {
	"$1" list-modules 2>/dev/null | awk '/Non-standard modules:/{s=0;next} /Standard modules:/{s=1;next} s && /^[a-z0-9_]+(\.[a-z0-9_]+)*$/'
}

# caddy_add_module <module id> <package> - give Caddy a build with that module.
# 1) Caddy's own 'add-package' (caddyserver.com build server - since 2026-11 it
#    answers 401 "Please log in or use an API key" to most servers);
# 2) Smart-Caddy's ready-made build from GitHub (sha256 checked, must hold the
#    module and every extra module the current build has).
# The old binary is kept as <bin>.smart-caddy.bak and put back on any failure.
caddy_add_module() {
	local mod="$1" pkg="$2" bin log tmp a want got missing
	have caddy || die "caddy is not installed"
	bin="$(readlink -f "$(command -v caddy)")"; log="$(mktemp)"
	cp -p "$bin" "$bin.smart-caddy.bak"
	info "adding $pkg to Caddy - asking caddyserver.com for a build (~40 MB)"
	# add-package keeps the modules this build already has (e.g. Cloudflare DNS)
	if caddy add-package "$pkg" >"$log" 2>&1 && caddy_has_module "$mod"; then
		rm -f "$log"; return 0
	fi
	grep -oE '"msg":"download failed[^"]*' "$log" | tail -n 1 | sed 's/^"msg":"/       /' >&2
	rm -f "$log"; caddy_bin_restore "$bin"
	case "$(uname -m)" in
		x86_64|amd64)  a=amd64 ;;
		aarch64|arm64) a=arm64 ;;
		*) warn "no ready-made Caddy build for $(uname -m)"; return 1 ;;
	esac
	info "caddyserver.com did not build it - downloading Smart-Caddy's Caddy build (standard + layer4 + Cloudflare DNS) from GitHub"
	tmp="$(mktemp -d)"
	if ! curl -fsSL --retry 2 --connect-timeout 20 --max-time 600 -o "$tmp/caddy" "$CADDY_BUILD_URL/caddy-linux-$a" \
		|| ! curl -fsSL --retry 2 --connect-timeout 20 --max-time 60 -o "$tmp/sum" "$CADDY_BUILD_URL/caddy-linux-$a.sha256"; then
		rm -rf "$tmp"; warn "could not download $CADDY_BUILD_URL/caddy-linux-$a"; return 1
	fi
	want="$(awk '{print $1; exit}' "$tmp/sum")"; got="$(sha256sum "$tmp/caddy" | awk '{print $1}')"
	if [[ -z "$want" || "$want" != "$got" ]]; then
		rm -rf "$tmp"; warn "the downloaded Caddy build does not match its sha256 - not used"; return 1
	fi
	chmod 755 "$tmp/caddy"
	if ! grep -qx "$mod" <<<"$("$tmp/caddy" list-modules 2>/dev/null || true)"; then
		rm -rf "$tmp"; warn "the downloaded Caddy build has no $mod module"; return 1
	fi
	missing="$(comm -23 <(caddy_extra_modules "$bin" | sort -u) <(caddy_extra_modules "$tmp/caddy" | sort -u))"
	if [[ -n "$missing" ]]; then
		rm -rf "$tmp"
		warn "the current Caddy has modules the ready-made build lacks: $(echo $missing)"
		return 1
	fi
	cp "$tmp/caddy" "$bin.smart-caddy.new" && mv -f "$bin.smart-caddy.new" "$bin"
	rm -rf "$tmp"
	caddy_has_module "$mod" || { caddy_bin_restore "$bin"; return 1; }
	ok "Caddy $(caddy version 2>/dev/null | awk '{print $1}') with layer4 + Cloudflare DNS installed (sha256 ${got:0:12})"
}

cf_install_module() {
	cf_module_ok && { ok "Caddy already has the Cloudflare DNS module"; return 0; }
	have caddy || die "caddy is not installed"
	local bin; bin="$(readlink -f "$(command -v caddy)")"
	if ! caddy_add_module "$CF_MODULE" "$CF_PKG"; then
		dim "caddyserver.com or github.com must be reachable; behind a filter set https_proxy and run it again"
		die "could not add the module - Caddy is unchanged"
	fi
	# a package upgrade would bring back a build without the module
	if have apt-mark && apt-mark hold caddy >/dev/null 2>&1; then
		ok "caddy package held - apt upgrades will not replace this build"
	fi
	if systemctl restart caddy; then
		ok "Caddy restarted with the Cloudflare DNS module"
	else
		caddy_bin_restore "$bin"; systemctl restart caddy || true
		die "Caddy did not start with the new build - the previous one is back"
	fi
}

# Everything a Cloudflare DNS site needs, or a clear reason why not.
cf_require() {
	local d="${1:-}"
	[[ -n "$(cf_token)" ]] || die "no Cloudflare API token yet - $SELF_NAME cloudflare token  (or Settings in the panel)"
	if ! cf_module_ok; then
		warn "Caddy has no Cloudflare DNS module yet"
		ask "Add it now? (downloads a Caddy build with the module, restarts Caddy)" y || die "cancelled"
		cf_install_module
	fi
	if [[ -n "$d" ]]; then
		local z; z="$(cf_zone_for "$d")" \
			|| die "$d is not in a Cloudflare zone this token can edit - add the zone to the token (Zone:DNS:Edit)"
		ok "$d is in the Cloudflare zone $z"
	fi
}

# Rewrite a site file's certificate setting: drop any tls line/block, then
# add the Cloudflare one (mode cloudflare) or nothing (mode http = Caddy's
# normal HTTP/TLS-ALPN check). Result on stdout.
cf_rewrite_tls() {
	python3 - "$1" "$2" "$CF_TLS_BLOCK" <<'PY'
import re, sys
path, mode, block = sys.argv[1], sys.argv[2], sys.argv[3]
text = open(path).read()
text = re.sub(r"^[ \t]*tls[ \t]*\{[ \t]*\n(?:[^\n]*\n)*?[ \t]*\}[ \t]*\n", "", text, flags=re.M)
text = re.sub(r"^[ \t]*tls[ \t]+[^\n{]*\n", "", text, flags=re.M)
if mode == "cloudflare":
    m = re.search(r"^(?!http://)[^\s#}][^\n]*\{[ \t]*\n([ \t]*bind[^\n]*\n)?", text, re.M)
    if not m:
        sys.exit("no HTTPS site block in " + path)
    text = text[:m.end()] + block + "\n" + text[m.end():]
sys.stdout.write(text)
PY
}

cf_status() {
	hdr "Cloudflare DNS certificates"
	if cf_module_ok; then ok "Caddy has the Cloudflare DNS module"
	else warn "Caddy has no Cloudflare DNS module  ->  $SELF_NAME cloudflare module"; fi
	cf_token_report
	local s; s="$(cf_sites | tr '\n' ' ')"
	if [[ -n "$s" ]]; then info "sites using it: $s"; else dim "no site uses it yet"; fi
}

# cloudflare [status | token [TOKEN|-] | module | clear]
cmd_cloudflare() {
	need_root cloudflare
	local sub="${1:-status}"; [[ $# -gt 0 ]] && shift
	case "$sub" in
		status) cf_status ;;
		token)
			local tok="${1:-}"
			# the panel passes it in the environment - never on a command line
			[[ "$tok" == "-" ]] && tok="${SMART_CADDY_CF_TOKEN:-}"
			if [[ -z "$tok" && -t 0 ]]; then
				read -r -s -p "  Cloudflare API token (Zone:DNS:Edit): " tok; echo
			fi
			tok="${tok//[[:space:]]/}"
			[[ "$tok" =~ ^[A-Za-z0-9._-]{20,200}$ ]] || die "that does not look like a Cloudflare API token"
			hdr "Checking the token with Cloudflare"
			local js zones
			js="$(cf_api "$tok" "/zones?per_page=50")" \
				|| die "Cloudflare refused the token (or api.cloudflare.com is unreachable from here)"
			zones="$(python3 -c 'import json,sys; print(" ".join(z["name"] for z in json.load(sys.stdin).get("result") or []))' <<<"$js" 2>/dev/null || true)"
			if [[ -n "$zones" ]]; then ok "token works - zones: $zones"
			else warn "the token works but sees no zones - give it Zone:DNS:Edit on your domains"; fi
			( umask 077; printf 'CF_API_TOKEN=%s\n' "$tok" > "$CF_ENV" )
			chmod 600 "$CF_ENV"
			mkdir -p "$(dirname "$CF_DROPIN")"
			printf '# written by smart-caddy: Cloudflare token for DNS-01 certificates\n[Service]\nEnvironmentFile=-%s\n' \
				"$CF_ENV" > "$CF_DROPIN"
			systemctl daemon-reload
			ok "token saved in $CF_ENV (root only)"
			if cf_module_ok; then
				systemctl restart caddy && ok "Caddy restarted to pick up the token"
			else
				dim "next: $SELF_NAME cloudflare module   (or 'Add module' in the panel)"
			fi ;;
		module) cf_install_module ;;
		clear|remove)
			local s; s="$(cf_sites | tr '\n' ' ')"
			[[ -z "$s" ]] || die "these sites still use Cloudflare DNS: $s- switch each first: $SELF_NAME cert <domain> http"
			rm -f "$CF_ENV" "$CF_DROPIN"; systemctl daemon-reload
			ok "token removed" ;;
		*) die "usage: $SELF_NAME cloudflare [status | token [TOKEN] | module | clear]" ;;
	esac
}

# cert <domain> cloudflare|http - how Caddy proves the domain to Let's Encrypt.
# The certificate on disk stays; the new method is used from the next issue on.
cert_method() {
	local d="$1" to="$2" f; f="$(site_file "$1")"
	grep -qE '^\s*tls\s+internal' "$f" && die "$d uses a self-signed certificate - edit the site to change that"
	grep -q "behind an Xray fallback" "$f" && die "$d is behind Xray - its certificate is on the Xray inbound"
	has_https_block "$f" || die "$d is plain HTTP - no certificate to manage"
	if [[ "$to" == cloudflare ]]; then
		site_uses_cf "$d" && { ok "$d already uses Cloudflare DNS"; return 0; }
		hdr "Switching $d to Cloudflare DNS"
		cf_require "$d"
	else
		site_uses_cf "$d" || ! grep -qE '^\s*tls\s+/' "$f" || die "$d uses a certbot certificate - hand it to Caddy first: $SELF_NAME cert $d caddy"
		site_uses_cf "$d" || { ok "$d already uses Caddy's normal HTTP check"; return 0; }
		hdr "Switching $d to the HTTP check"
	fi
	local tmp; tmp="$(mktemp)"
	cf_rewrite_tls "$f" "$to" > "$tmp" || { rm -f "$tmp"; die "could not rewrite $f"; }
	stage_edit "$f"; write_inplace "$f" "$tmp"
	apply
	if wait_cert "$d"; then
		ok "Caddy holds the certificate, expires: $(cert_expiry "$d")"
		[[ "$to" == cloudflare ]] && dim "it is renewed through Cloudflare DNS from now on"
	else
		warn "not issued yet"
		dim "check: journalctl -u caddy -n 40 --no-pager | grep -iE 'acme|cloudflare'"
	fi
}

# Wait up to ~60 s for Caddy to hold a certificate for <domain>.
wait_cert() {
	caddy_has_cert "$1" && return 0
	printf '%s[info]%s waiting for certificate issuance' "$C_INF" "$C_OFF"
	local i
	for i in $(seq 1 30); do
		caddy_has_cert "$1" && { printf '\n'; return 0; }
		printf '.'; sleep 2
	done
	printf '\n'; return 1
}

# HTTP check failed: switch <domain> to Cloudflare DNS when that can work.
cf_fallback() {
	local d="$1" f; f="$(site_file "$1")"
	[[ -n "$(cf_token)" ]] && cf_module_ok && cf_zone_for "$d" >/dev/null || return 1
	info "Let's Encrypt could not reach $d over HTTP - trying Cloudflare DNS instead"
	local tmp; tmp="$(mktemp)"
	cf_rewrite_tls "$f" cloudflare > "$tmp" || { rm -f "$tmp"; return 1; }
	stage_edit "$f"; write_inplace "$f" "$tmp"; rm -f "$tmp"
	apply
	wait_cert "$d"
}

# =============================================================================
#  del
# =============================================================================
cmd_del() {
	need_root del
	local domain="${1:-}"; [[ -n "$domain" ]] || die "which domain?"
	shift || true

	local cert_action="ask"
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--keep-cert)  cert_action="keep";  shift ;;
			--purge-cert) cert_action="purge"; shift ;;
			--yes|-y)     ASSUME_YES=1;        shift ;;
			*) die "unknown option: $1" ;;
		esac
	done

	local f; f="$(site_file "$domain")"
	[[ -f "$f" ]] || die "$domain not found in $SITES_DIR  (see: $SELF_NAME list)"

	local target; target=$(grep -oP 'reverse_proxy \K[^ {]+' "$f" | tail -1 || echo "?")  # last one: routes come first, the main backend last
	hdr "Removing $domain"
	dim "current target: $target"

	if [[ $ASSUME_YES -eq 0 ]]; then
		ask "Remove this proxy config?" y || { info "cancelled"; exit 0; }
	fi

	stage_edit "$f"
	rm -f "$f"
	apply
	ok "proxy config removed - the domain is no longer served"

	local kind; kind="$(cert_kind "$domain")"
	if [[ "$kind" == "none" ]]; then
		info "no stored certificate for this domain - nothing else to clean up"
		return
	fi

	hdr "Certificate"
	ok "a certificate exists for $domain  (type: $kind)"
	dim "expires: $(cert_expiry "$domain")"
	case "$kind" in
		certbot) dim "path: $LE_LIVE/$domain/" ;;
		caddy)   dim "path: $(caddy_cert_dir "$domain")/" ;;
	esac

	local do_purge=1
	case "$cert_action" in
		keep)  do_purge=1 ;;
		purge) do_purge=0 ;;
		ask)
			echo
			dim "Keeping it means a future 'add' for this domain reuses it instantly,"
			dim "with no new Let's Encrypt request and no rate-limit consumed."
			ask "Delete the certificate as well?" n && do_purge=0 || do_purge=1 ;;
	esac

	if [[ $do_purge -eq 1 ]]; then
		ok "certificate kept"
		dim "delete later with: $SELF_NAME del-cert $domain"
	else
		del_cert "$domain" "$kind"
	fi
}

del_cert() {
	local domain="$1" kind="${2:-}"
	[[ -z "$kind" ]] && kind="$(cert_kind "$domain")"
	case "$kind" in
		certbot)
			if have certbot; then
				certbot delete --cert-name "$domain" --non-interactive \
					&& ok "certbot certificate deleted" \
					|| warn "certbot could not delete it - check 'certbot certificates' for the real name"
			else
				warn "certbot not installed - remove the files manually"
			fi ;;
		caddy)
			rm -rf -- "$(caddy_cert_dir "$domain")" && ok "Caddy certificate deleted" ;;
		none) info "no certificate found" ;;
	esac
}

cmd_del_cert() {
	need_root del-cert
	local d="${1:-}"; [[ -n "$d" ]] || die "which domain?"
	local kind; kind="$(cert_kind "$d")"
	[[ "$kind" == "none" ]] && { info "no certificate for $d"; exit 0; }
	[[ -f "$(site_file "$d")" ]] && \
		warn "$d still has an active config - Caddy will just get a new certificate"
	ok "certificate found ($kind), expires: $(cert_expiry "$d")"
	ask "Really delete it?" n || { info "cancelled"; exit 0; }
	del_cert "$d" "$kind"
}

# =============================================================================
#  repair / list / doctor
# =============================================================================
# The caddy package ships a placeholder site that grabs :80. On a box where
# something else already owns that port, Caddy refuses to start at all - and
# the error names a port, not this block, so it is easy to misread.
has_stock_default_site() {
	grep -qE '^[ \t]*:80[ \t]*\{' "$CADDYFILE" 2>/dev/null \
		&& grep -q '/usr/share/caddy' "$CADDYFILE" 2>/dev/null
}

remove_stock_default_site() {
	local tmp; tmp="$(mktemp)"
	awk '
		function cntc(s, ch,   t){ t=s; return gsub(ch,"",t) }
		BEGIN { depth=0; drop=0 }
		{
			op=cntc($0,"{"); cl=cntc($0,"}")
			if (!drop && depth==0 && $0 ~ /^[ \t]*:80[ \t]*\{/) {
				drop=1; depth=op-cl
				if (depth<=0) drop=0
				next
			}
			if (drop) { depth += op-cl; if (depth<=0) drop=0; next }
			print
		}
	' "$CADDYFILE" > "$tmp"
	stage_edit "$CADDYFILE"
	write_inplace "$CADDYFILE" "$tmp"
}

sites_import_present() {
	[[ -f "$CADDYFILE" ]] && grep -qE "^[[:space:]]*import[[:space:]]+${SITES_DIR//./\\.}/\*\.caddy([[:space:]]|$)" "$CADDYFILE"
}

# If another program (e.g. DNSGuard) rewrote Caddyfile and dropped our
# sites.d import line, restore it so sites managed by smart-caddy load again.
ensure_sites_import() {
	SITES_IMPORT_CHANGED=0
	[[ -f "$CADDYFILE" ]] || return 0
	mkdir -p "$SITES_DIR"
	sites_import_present && return 0
	stage_edit "$CADDYFILE"
	printf '\n# --- sites managed by %s ---\nimport %s/*.caddy\n' \
		"$SELF_NAME" "$SITES_DIR" >> "$CADDYFILE"
	SITES_IMPORT_CHANGED=1
	[[ "${1:-}" != quiet ]] && ok "restored 'import ${SITES_DIR}/*.caddy' in $CADDYFILE"
}

# When DNSGuard or any other program (Xray, Nginx, HAProxy, ...) takes :443
# AFTER Smart-Caddy was installed, move Caddy to loopback (8081/8444 + PROXY
# protocol), rebind sites to 127.0.0.1, and register them in DNSGuard if present.
ensure_front_proxy() {
	FRONT_PROXY_CHANGED=0
	local has_dg=0 o443="" front_name=""
	dnsguard_present && has_dg=1
	local cur_fp; cur_fp="$(caddy_front_port)"
	if [[ $has_dg -eq 0 ]]; then
		[[ -n "$cur_fp" ]] && return 0
		o443="$(port_owner 443)"
		[[ -z "$o443" || "$o443" == caddy ]] && return 0
		front_name="$o443"
	else
		front_name="DNSGuard"
	fi

	local hp="" http_p=""
	if [[ $has_dg -eq 1 ]]; then
		hp="$(grep -oP '^SNI_LOCAL=[^:]*:\K\d+' "$DNSGUARD_ENV" | head -1 || true)"
		http_p="$(grep -oP '^SNI_LOCAL_HTTP=[^:]*:\K\d+' "$DNSGUARD_ENV" | head -1 || true)"
	fi
	[[ -z "$hp" ]] && hp=8444
	[[ -z "$http_p" ]] && http_p=8081

	if [[ "$cur_fp" != "$hp" ]]; then
		stage_edit "$CADDYFILE"
		python3 - "$CADDYFILE" "$http_p" "$hp" <<'DG_GLOBAL_PY'
import re, sys

path, http_p, https_p = sys.argv[1], sys.argv[2], sys.argv[3]
text = open(path, encoding="utf-8").read()
lines = text.splitlines()

# Extract or create leading global options block { ... }.
if lines and lines[0].strip() == "{":
    depth, end = 0, 0
    for i, ln in enumerate(lines):
        s = ln.strip()
        if s and not s.startswith("#"):
            depth += s.count("{") - s.count("}")
        if depth == 0:
            end = i
            break
    gbody = lines[1:end]
    rest = lines[end + 1:]
else:
    gbody = []
    rest = lines

# Strip stale http_port / https_port / auto_https lines inside global block.
clean = []
for ln in gbody:
    st = ln.strip()
    if re.match(r"^(http_port|https_port|auto_https)\b", st):
        continue
    clean.append(ln)

has_pp = any("proxy_protocol" in ln for ln in clean)
prefix = [
    f"\thttp_port {http_p}",
    f"\thttps_port {https_p}",
    "\tauto_https disable_redirects",
]
if not has_pp:
    prefix += [
        "\tservers {",
        "\t\tlistener_wrappers {",
        "\t\t\tproxy_protocol {",
        "\t\t\t\ttimeout 5s",
        "\t\t\t\tallow 127.0.0.1/32",
        "\t\t\t}",
        "\t\t\ttls",
        "\t\t}",
        "\t\tprotocols h1 h2",
        "\t}",
    ]

out = ["{"] + prefix + clean + ["}"] + rest
with open(path, "w", encoding="utf-8") as fh:
    fh.write("\n".join(out).rstrip("\n") + "\n")
DG_GLOBAL_PY
		FRONT_PROXY_CHANGED=1
		ok "Caddyfile switched behind $front_name (127.0.0.1:$http_p / 127.0.0.1:$hp + proxy_protocol)"
	fi

	# Ensure every active site binds 127.0.0.1 and has an http:// -> https:// block.
	local ff fd added_dg=0
	shopt -s nullglob
	for ff in "$SITES_DIR"/*.caddy; do
		fd="$(basename "$ff" .caddy)"
		grep -q 'behind an Xray fallback' "$ff" && continue
		if grep -qE '^\s*bind\s+' "$ff" && ! grep -qE '^\s*bind\s+127\.0\.0\.1' "$ff"; then
			stage_edit "$ff"
			sed -i -E 's/^([ \t]*bind)[ \t]+.+$/\1 127.0.0.1/' "$ff"
			FRONT_PROXY_CHANGED=1
			ok "$fd: rebound to 127.0.0.1"
		elif ! grep -qE '^\s*bind\s+' "$ff"; then
			stage_edit "$ff"
			sed -i -E '0,/^[^#\t ][^{\n]*\{/{s/^([^#\t ][^{\n]*\{)$/\1\n\tbind 127.0.0.1/}' "$ff"
			FRONT_PROXY_CHANGED=1
			ok "$fd: added bind 127.0.0.1"
		fi
		if ! grep -qiE "^[ \t]*http://${fd//./\\.}([,: {]|\$)" "$ff"; then
			stage_edit "$ff"
			redirect_block "$fd" >> "$ff"
			FRONT_PROXY_CHANGED=1
			ok "$fd: added http -> https redirect block"
		fi
		if [[ $has_dg -eq 1 ]] && ! dnsguard_covers "$fd"; then
			local cur; cur="$(grep -oP '^SNI_LOCAL_NAMES=\K.*' "$DNSGUARD_ENV" | head -1 || true)"
			if grep -q '^SNI_LOCAL_NAMES=' "$DNSGUARD_ENV"; then
				sed -i "s|^SNI_LOCAL_NAMES=.*|SNI_LOCAL_NAMES=${cur:+$cur,}$fd|" "$DNSGUARD_ENV"
			else
				printf 'SNI_LOCAL_NAMES=%s\n' "$fd" >> "$DNSGUARD_ENV"
			fi
			added_dg=1
			ok "$fd: added to DNSGuard SNI_LOCAL_NAMES"
		fi
	done
	shopt -u nullglob

	if [[ $added_dg -eq 1 ]]; then
		if [[ "${SMART_CADDY_SOURCE:-}" == "panel" ]]; then
			if command -v systemd-run >/dev/null 2>&1; then
				systemd-run --quiet --no-block --on-active=1s systemctl restart dnsguard 2>/dev/null || true
			else
				nohup sh -c 'sleep 1; systemctl restart dnsguard' </dev/null >/dev/null 2>&1 &
			fi
			ok "DNSGuard will reload in 1s with updated SNI_LOCAL_NAMES"
		elif systemctl restart dnsguard 2>/dev/null; then
			ok "DNSGuard restarted with updated SNI_LOCAL_NAMES"
		else
			warn "updated SNI_LOCAL_NAMES in $DNSGUARD_ENV but could not restart dnsguard"
		fi
	elif [[ $has_dg -eq 0 && $FRONT_PROXY_CHANGED -eq 1 ]]; then
		dim "point $front_name's SNI/TLS passthrough at 127.0.0.1:$hp (PROXY protocol) and HTTP at 127.0.0.1:$http_p"
	fi
}

cmd_repair() {
	need_root repair
	hdr "Repairing file permissions"
	fix_perms
	local grp; grp="$(caddy_group)"
	ok "$CADDYFILE -> 0644 root:$grp"
	[[ -d "$SITES_DIR" ]] && ok "$SITES_DIR -> 0755, *.caddy -> 0644 root:$grp"
	if have setfacl && [[ -d /etc/letsencrypt ]]; then
		setfacl -R -m "u:${CADDY_USER}:rX" /etc/letsencrypt/live /etc/letsencrypt/archive 2>/dev/null \
			&& ok "certbot ACL refreshed"
	fi

	hdr "Repairing Caddy startup"
	if has_stock_default_site; then
		local o80; o80="$(port_owner 80)"
		if [[ -n "$o80" && "$o80" != caddy ]]; then
			warn "the stock ':80' site from the caddy package is still in your Caddyfile"
			dim "but :80 is held by '$o80', so Caddy cannot start at all - and the"
			dim "error it prints names the port, not this block."
			if ask "Remove that placeholder site?" y; then
				remove_stock_default_site
				ok "removed - serving files from /usr/share/caddy was never the point"
			fi
		else
			info "the stock ':80' site is present but nothing else holds that port"
			dim "harmless for now; remove it if you want Caddy to serve only your sites"
		fi
	else
		ok "no leftover placeholder site"
	fi
	ensure_front_proxy
	ensure_sites_import
	if [[ $FRONT_PROXY_CHANGED -eq 1 || $SITES_IMPORT_CHANGED -eq 1 ]]; then
		if caddy_validate >/dev/null 2>&1; then
			clear_stage
			if [[ $FRONT_PROXY_CHANGED -eq 1 ]]; then
				systemctl restart caddy 2>/dev/null && ok "Caddy restarted behind front proxy" \
					|| { warn "Caddy did not start:"; last_caddy_error | sed 's/^/       /'; }
			else
				systemctl reload caddy 2>/dev/null && ok "Caddy reloaded with sites.d import" \
					|| { warn "Caddy did not reload:"; last_caddy_error | sed 's/^/       /'; }
			fi
		else
			rollback; warn "Caddy rejected the front-proxy/import change - files restored"
		fi
	fi
	ensure_h3_off
	if [[ $H3_CHANGED -eq 1 ]]; then
		if caddy_validate >/dev/null 2>&1; then
			clear_stage
			systemctl restart caddy 2>/dev/null && ok "Caddy restarted without HTTP/3" \
				|| { warn "Caddy did not start:"; last_caddy_error | sed 's/^/       /'; }
		else
			rollback; warn "Caddy rejected the HTTP/3 change - Caddyfile restored"
		fi
	elif h3_must_be_off; then
		ok "HTTP/3 already off - UDP 443 stays free for other programs"
	fi
	ensure_real_ip
	if [[ $REALIP_CHANGED -eq 1 ]]; then
		if caddy_validate >/dev/null 2>&1; then
			clear_stage
			systemctl reload caddy 2>/dev/null && ok "Caddy reloaded" \
				|| { warn "Caddy did not reload:"; last_caddy_error | sed 's/^/       /'; }
		else
			rollback; warn "Caddy rejected the real-IP change - files restored"
		fi
	else
		ok "real visitor IP behind Cloudflare already set up"
	fi
	sni_fallback_apply

	hdr "Repairing the panel service"
	if [[ -f "$UI_UNIT" && ! -f /etc/smart-caddy-panel.json ]]; then
		# The panel refuses to start without credentials, and systemd keeps
		# retrying, so the journal fills with the same failure forever.
		warn "the panel service is installed but has no credentials"
		systemctl disable --now smart-caddy-ui >/dev/null 2>&1 || true
		systemctl reset-failed smart-caddy-ui >/dev/null 2>&1 || true
		ok "stopped and disabled it, so it stops restart-looping"
		dim "set it up properly with:  $SELF_NAME panel <domain>"
	elif [[ -f "$UI_UNIT" ]] && ! systemctl is-active --quiet smart-caddy-ui; then
		systemctl reset-failed smart-caddy-ui >/dev/null 2>&1 || true
		systemctl restart smart-caddy-ui >/dev/null 2>&1 || true
		sleep 1
		systemctl is-active --quiet smart-caddy-ui \
			&& ok "panel service restarted" \
			|| warn "panel service still not starting - journalctl -u smart-caddy-ui -n 20"
	else
		ok "nothing to fix"
	fi

	hdr "Repairing the panel login"
	# Older versions fronted the panel with Caddy's basic_auth, which is what
	# produces the browser's native credential box. The panel now owns its
	# login, but an existing site file still carries the old directive -
	# 'install' never rewrites files it did not just create.
	local pf legacy=0
	shopt -s nullglob
	for pf in "$SITES_DIR"/*.caddy; do
		grep -q 'smart-caddy web panel' "$pf" || continue
		grep -qE '^\s*(basic_auth|basicauth)\s*\{' "$pf" || continue
		local ptmp; ptmp="$(mktemp)"
		awk '
			BEGIN { skip = 0 }
			/^[ \t]*(basic_auth|basicauth)[ \t]*\{/ { skip = 1; next }
			skip && /^[ \t]*\}[ \t]*$/              { skip = 0; next }
			skip { next }
			{ print }
		' "$pf" > "$ptmp"
		write_inplace "$pf" "$ptmp"
		ok "$(basename "$pf" .caddy): removed the old basic_auth block"
		dim "the panel's own sign-in page takes over - no more browser popup"
		legacy=1
	done
	shopt -u nullglob
	if [[ $legacy -eq 1 ]] && [[ ! -f /etc/smart-caddy-panel.json ]]; then
		warn "no panel credentials exist yet"
		dim "run:  $SELF_NAME panel <domain>   to set a username and password"
	fi
	[[ $legacy -eq 0 ]] && ok "nothing to fix"

	hdr "Repairing WebSocket support"
	local f fixed=0
	shopt -s nullglob
	for f in "$SITES_DIR"/*.caddy; do
		grep -q 'transport http {' "$f" || continue
		grep -q 'versions ' "$f" && continue
		local tmp; tmp="$(mktemp)"
		awk '{
			print
			if ($0 ~ /transport http \{/) {
				match($0, /^[ \t]*/)
				printf "%s\tversions 1.1\n", substr($0, RSTART, RLENGTH)
			}
		}' "$f" > "$tmp"
		write_inplace "$f" "$tmp"
		ok "$(basename "$f" .caddy): pinned HTTP/1.1 to the backend (fixes WebSocket)"
		fixed=1
	done
	shopt -u nullglob
	[[ $fixed -eq 0 ]] && ok "nothing to fix" || true
	if caddy_can_read "$CADDYFILE"; then ok "user '$CADDY_USER' can read the config"
	else warn "user '$CADDY_USER' still cannot read it - check: namei -l $CADDYFILE"; fi
	if ! caddy_validate >/dev/null 2>&1; then
		warn "the config is still invalid:"
		caddy_validate 2>&1 | grep -i error | head -5 | sed 's/^/       /'
	elif systemctl reload caddy 2>/dev/null || systemctl restart caddy 2>/dev/null; then
		ok "Caddy reloaded"
	else
		warn "Caddy still will not start. Its own words:"
		journalctl -u caddy -n 15 --no-pager 2>/dev/null \
			| grep -iE 'error|already in use' | tail -3 | sed 's/^/       /' || true
		local o80 o443; o80="$(port_owner 80)"; o443="$(port_owner 443)"
		if [[ -n "$o80" || -n "$o443" ]]; then
			echo
			dim "':80' is held by '${o80:-nothing}', ':443' by '${o443:-nothing}'."
			dim "If that is Xray bound to every interface, Caddy cannot take those"
			dim "ports at all. Put your sites behind Xray instead:"
			dim "    $SELF_NAME add <domain> <port> --behind-xray"
		fi
	fi
}

cmd_list() {
	shopt -s nullglob
	local files=("$SITES_DIR"/*.caddy)
	shopt -u nullglob
	if [[ ${#files[@]} -eq 0 ]]; then
		info "no sites yet  ($SELF_NAME add <domain> <port>)"
		return
	fi
	printf '%s%-30s %-16s %-26s %-9s %s%s\n' "$C_B" "DOMAIN" "PATH" "TARGET" "CERT" "EXPIRES" "$C_OFF"
	printf '%s\n' "$(printf -- '-%.0s' {1..104})"
	local f d t k e p
	for f in "${files[@]}"; do
		d=$(basename "$f" .caddy)
		t=$(grep -oP 'reverse_proxy \K(https?://)?[^ {]+' "$f" | tail -1 || true)
		if [[ -z "$t" ]]; then
			t=$(grep -oP '^\s*root \* \K\S+' "$f" | head -1 || true)
			[[ -n "$t" ]] && t="dir:$t"
		fi
		if [[ -z "$t" ]]; then
			t=$(grep -oP '^\s*redir \K\S+' "$f" | head -1 || true)
			[[ -n "$t" ]] && t="redir:${t%\{uri\}}"
		fi
		[[ -z "$t" ]] && t="?"
		p=$(grep -oP '^\s*(@app path|# app base path:) \K\S+' "$f" | head -1 || echo "/")
		if grep -q 'tls internal' "$f"; then k="internal"; else k="$(cert_kind "$d")"; fi
		e=$(cert_expiry "$d" 2>/dev/null || echo "-")
		[[ ${#t} -gt 26 ]] && t="${t:0:23}..."
		printf '%-30s %-16s %-26s %-9s %s\n' "$d" "$p" "$t" "$k" "$e"
	done
}

cmd_doctor() {
	hdr "1  Listeners on :80 and :443"
	ss -tnlp 2>/dev/null | grep -E ':(80|443)\b' | sed 's/^/       /' || dim "(none)"

	hdr "2  Installation"
	if [[ -x "/usr/local/bin/$SELF_NAME" ]]; then
		ok "command installed at /usr/local/bin/$SELF_NAME"
	else
		warn "/usr/local/bin/$SELF_NAME is missing - this install is incomplete"
		dim "fix with:  sudo $(self_invocation) install"
	fi
	[[ -f "$UI_PY" ]] && ok "panel source at $UI_PY" \
		|| dim "no web panel installed (optional)"
	if sites_import_present; then
		ok "Caddyfile imports ${SITES_DIR}/*.caddy"
	elif [[ -f "$CADDYFILE" ]]; then
		warn "$CADDYFILE is missing 'import ${SITES_DIR}/*.caddy' - sites in $SITES_DIR are not loaded"
		dim "fix: $SELF_NAME repair"
	fi

	hdr "3  Caddy service"
	if systemctl is-active caddy >/dev/null 2>&1; then ok "running"
	else warn "not running"; dim "journalctl -u caddy -n 30 --no-pager"; fi
	if caddy_validate >/dev/null 2>&1; then ok "config is valid"
	else
		warn "config is invalid:"
		caddy_validate 2>&1 | grep -i error | head -8 | sed 's/^/       /'
	fi

	hdr "4  File permissions"
	if [[ -f "$CADDYFILE" ]]; then
		dim "$(stat -c '%A %U:%G  %n' "$CADDYFILE")"
		if caddy_can_read "$CADDYFILE"; then ok "user '$CADDY_USER' can read the config"
		else
			warn "user '$CADDY_USER' CANNOT read the config - every reload will fail"
			dim "fix: $SELF_NAME repair"
		fi
	fi

	hdr "5  bind directives"
	if [[ -z "$FRONT_IP" ]]; then
		info "FRONT_IP not set - fine on a single-IP host, dangerous otherwise"
	elif find_unbound_blocks; then
		warn "the blocks above have no 'bind' - they will collide on :80/:443"
		dim "fix: $SELF_NAME fixbind"
	else
		ok "all blocks bound to $FRONT_IP"
	fi

	hdr "5a UDP 443 (HTTP/3)"
	local u443; u443="$(udp443_owner)"
	if [[ -n "$(caddy_front_port)" ]]; then
		dim "Caddy is behind a front proxy - not on :443"
	elif h3_must_be_off; then
		local need=0 a ha; ha=" $(h3_off_addrs | tr '\n' ' ') "
		while read -r a; do
			if [[ "$ha" == *" $a "* ]]; then ok "HTTP/3 off on $a"
			else warn "HTTP/3 still on for $a${u443:+ - '$u443' needs UDP 443}"; need=1; fi
		done < <(caddy_https_addrs)
		[[ $need -eq 0 ]] || dim "fix: $SELF_NAME repair   (Caddy may fail to start after a reboot)"
	else
		ok "no other program on UDP 443 - Caddy may serve HTTP/3"
	fi

	if sni_mode_on; then
		hdr "5d Caddy's SNI router"
		if l4_module_ok; then ok "on - Caddy routes :443/:80 by name (layer4 module present)"
		else warn "on, but Caddy lost its layer4 module (a package upgrade?) - Caddy cannot start"; dim "fix: $SELF_NAME sni enable"; fi
	fi

	hdr "5c Real visitor IP behind Cloudflare"
	local rip_old
	rip_old="$(grep -lE 'X-Real-IP \{remote_host\}|X-Forwarded-Port \{server_port\}' "$SITES_DIR"/*.caddy 2>/dev/null \
		| xargs -r -n1 basename | tr '\n' ' ' || true)"
	if ! grep -q 'client_ip_headers' "$CADDYFILE" 2>/dev/null; then
		warn "Caddy does not read CF-Connecting-IP - CDN traffic shows Cloudflare's IPs"
		dim "fix: $SELF_NAME repair"
	elif [[ -n "$rip_old" ]]; then
		warn "old proxy headers in: $rip_old"
		dim "fix: $SELF_NAME repair"
	else
		ok "Cloudflare edges trusted, sites send {client_ip}"
	fi

	local cfs; cfs="$(cf_sites | tr '\n' ' ')"
	if [[ -n "$cfs" ]]; then
		hdr "5b Cloudflare DNS certificates"
		info "sites: $cfs"
		if cf_module_ok; then ok "Caddy has the Cloudflare DNS module"
		else
			warn "Caddy lost its Cloudflare DNS module (a package upgrade?) - Caddy cannot start with these sites"
			dim "fix: $SELF_NAME cloudflare module"
		fi
		cf_token_report
	fi

	hdr "6  certbot certificate access"
	if [[ -d /etc/letsencrypt/archive ]]; then
		if caddy_can_read /etc/letsencrypt/archive; then ok "user '$CADDY_USER' can read them"
		else
			warn "user '$CADDY_USER' cannot read certbot certs"
			dim "fix: $SELF_NAME repair"
		fi
	else
		dim "certbot not present on this host"
	fi

	local dfp; dfp="$(caddy_front_port)"
	if [[ -n "$dfp" ]]; then
		hdr "6a Front proxy"
		ok "Caddy sits behind a front proxy - it hands traffic to 127.0.0.1:$dfp"
		local ff fd dg_fix=0
		shopt -s nullglob
		for ff in "$SITES_DIR"/*.caddy; do
			fd=$(basename "$ff" .caddy)
			grep -q 'behind an Xray fallback' "$ff" && continue
			if grep -qE '^\s*bind\s+' "$ff" && ! grep -qE '^\s*bind\s+127\.0\.0\.1' "$ff"; then
				warn "$fd: bound to a public address - behind a front proxy it must be 127.0.0.1"
				dg_fix=1
			fi
			if dnsguard_present; then
				if dnsguard_covers "$fd"; then ok "$fd: DNSGuard hands it to Caddy"
				else warn "$fd: DNSGuard does not hand it over - add it to SNI_LOCAL_NAMES in $DNSGUARD_ENV"; dg_fix=1; fi
			fi
		done
		shopt -u nullglob
		[[ $dg_fix -eq 1 ]] && dim "fix: $SELF_NAME repair"
	elif dnsguard_present; then
		hdr "6a Front proxy"
		warn "DNSGuard is installed ($DNSGUARD_ENV) and owns :80/:443, but Caddy is still configured for direct :80/:443"
		dim "fix: $SELF_NAME repair"
	else
		local o443; o443="$(port_owner 443)"
		if [[ -n "$o443" && "$o443" != caddy ]]; then
			hdr "6a Front proxy"
			warn "another program ('$o443') owns :443, while Caddy is still configured for direct :80/:443"
			dim "fix: $SELF_NAME repair"
		fi
	fi

	hdr "6b Certificate renewal"
	local cf cd cany=0
	shopt -s nullglob
	for cf in "$SITES_DIR"/*.caddy; do
		cd=$(basename "$cf" .caddy)
		grep -qE '^\s*tls\s+/' "$cf" || continue
		cany=1
		if certbot_renew_ok "$cd"; then
			ok "$cd: certbot can renew it"
		else
			warn "$cd: certbot cannot renew it here - expires $(cert_expiry "$cd" 2>/dev/null || echo '?')"
			dim "fix: $SELF_NAME cert $cd caddy"
		fi
	done
	shopt -u nullglob
	[[ $cany -eq 0 ]] && ok "every HTTPS site gets its certificate from Caddy, which renews it itself"

	hdr "7  WebSocket support"
	local wsbad=0 f
	shopt -s nullglob
	for f in "$SITES_DIR"/*.caddy; do
		grep -q 'transport http {' "$f" || continue
		if ! grep -q 'versions ' "$f"; then
			warn "$(basename "$f" .caddy): TLS backend without 'versions 1.1'"
			dim "Caddy may speak HTTP/2 to it, which cannot carry a WebSocket"
			dim "upgrade - live traffic / speed panels stay blank"
			wsbad=1
		fi
	done
	shopt -u nullglob
	if [[ $wsbad -eq 1 ]]; then dim "fix: $SELF_NAME repair"
	else ok "no TLS backends missing an HTTP version pin"; fi

	hdr "8  Xray fallbacks"
	shopt -s nullglob
	local xf xdests xport xany=0
	xdests="$(xray_fallback_dests)"
	for xf in "$SITES_DIR"/*.caddy; do
		grep -q 'behind an Xray fallback' "$xf" || continue
		xany=1
		xport=$(grep -oP 'http://[^:]+:\K[0-9]+' "$xf" | head -1 || true)
		if [[ -z "$xdests" ]]; then
			info "$(basename "$xf" .caddy): expects an Xray fallback to :$xport"
			dim "could not read an Xray config to confirm it"
		elif grep -qx "$xport" <<<"$xdests"; then
			ok "$(basename "$xf" .caddy): Xray falls back to :$xport"
		else
			warn "$(basename "$xf" .caddy): no Xray fallback points at :$xport"
			dim "the domain will look dead until you add that row in x-ui"
		fi
	done
	shopt -u nullglob
	# names the SNI router hands to Xray: browsers come back through a fallback
	local sl sd st sp
	while IFS= read -r sl; do
		sd="${sl%%=*}"; st="${sl#*=}"
		[[ -f "$(site_file "$sd")" ]] || continue
		xany=1
		sp=$(grep -A6 -F "$SNIFB_BEGIN" "$(site_file "$sd")" | grep -oP '^http://[^:]+:\K[0-9]+' | head -1 || true)
		if [[ -z "$sp" ]]; then
			warn "$sd: :443 goes to Xray ($st) and the site has no fallback listener"
			dim "fix: $SELF_NAME repair"
		elif [[ -n "$xdests" ]] && ! grep -qx "$sp" <<<"$xdests"; then
			warn "$sd: :443 goes to Xray ($st), but Xray does not fall back to :$sp - browsers get no answer"
			dim "only VLESS / Trojan over TCP + TLS can fall back; fix: $SELF_NAME repair"
		else
			ok "$sd: :443 goes to Xray ($st), browsers fall back to the site (:$sp)"
		fi
	done < <(sni_routes_all)
	[[ $xany -eq 0 ]] && dim "(no sites are behind an Xray fallback)"

	if [[ -r "$XUI_DB" ]]; then
		hdr "8a x-ui behind Caddy"
		xui_doctor
	fi

	hdr "9  Sites"
	cmd_list

	hdr "10  DNS"
	shopt -s nullglob
	local f d r
	for f in "$SITES_DIR"/*.caddy; do
		d=$(basename "$f" .caddy)
		r=$(dig +short "$d" @1.1.1.1 2>/dev/null | grep -E '^[0-9.]+$' | head -1) || true
		if [[ -z "$r" ]];                                 then warn "$d -> no A record"
		elif ip_is_cloudflare "$r"; then
			# Cloudflare SSL "Flexible" fetches the origin over http://, Caddy
			# sends it to https://, Cloudflare passes that on: an endless loop
			local loc
			loc=$(curl -s -o /dev/null --max-time 8 --max-redirs 0 -w '%{http_code} %{redirect_url}' "https://$d/" 2>/dev/null || true)
			if [[ "$loc" =~ ^30[1278]\ https://${d//./\\.}/?$ ]]; then
				warn "$d -> Cloudflare ($r), redirect loop: Cloudflare SSL mode is \"Flexible\""
				dim "in Cloudflare: SSL/TLS -> Overview -> Full (strict)"
			else
				ok "$d -> Cloudflare ($r)"
			fi
		elif [[ -n "$FRONT_IP" && "$r" != "$FRONT_IP" ]]; then
			# another CDN in front (ArvanCloud) answers with its own address
			local srv
			srv=$(curl -sI --max-time 8 "https://$d/" 2>/dev/null | tr -d '\r' \
				| awk -F': *' 'tolower($1)=="server"{print $2; exit}' || true)
			if [[ "$srv" =~ ^[Aa]rvan[Cc]loud ]]; then ok "$d -> ArvanCloud CDN ($r)"
			else warn "$d -> $r  (expected $FRONT_IP)"; fi
		else ok "$d -> $r"; fi
	done
	shopt -u nullglob
	echo

	hdr "11  Recent Caddy errors"
	local errs hung
	errs=$(journalctl -u caddy --since "1 hour ago" --no-pager 2>/dev/null \
		| grep -iE '"level":"error"|denied|already in use' || true)
	# a visitor or scanner that hangs up mid-connection - noise, not a fault
	hung=$(grep -cE 'connection reset by peer|broken pipe' <<<"$errs" || true)
	errs=$(grep -vE 'connection reset by peer|broken pipe' <<<"$errs" | sed '/^$/d' | tail -5 || true)
	if [[ -n "$errs" ]]; then sed 's/^/       /' <<<"$errs"
	else dim "(none in the last hour)"; fi
	if [[ "${hung:-0}" -gt 0 ]]; then dim "$hung connection(s) closed early by the other side (visitors, scanners) - normal"; fi
	echo
}


# =============================================================================
#  import - adopt sites that already live in the Caddyfile
#
#  A box that ran Caddy before smart-caddy keeps its sites in the Caddyfile
#  itself, where neither 'list' nor the panel can see them. 'import' moves each
#  domain block, byte for byte, into its own file under sites.d - the served
#  config is identical, it just becomes manageable. Blocks with no domain name
#  (:80, localhost, a bare IP) and snippets stay where they are.
# =============================================================================

# caddyfile_scan <tsv|json> - top-level blocks of the Caddyfile.
# A brace only opens or closes a block when it stands alone as a token, so
# placeholders such as {host} or {$DOMAIN} never upset the depth count.
caddyfile_scan() {
	python3 - "$1" "$CADDYFILE" "$SITES_DIR" <<'CADDYFILE_SCAN_PY'
import json, os, re, sys

mode, path, sites_dir = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    src = open(path).read()
except OSError:
    print("[]" if mode == "json" else "")
    sys.exit(0)
lines = src.split("\n")
RE_DOM = re.compile(r"^(?=.{1,253}$)([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$")

def standalone(i):
    before = src[i - 1] if i > 0 else "\n"
    after = src[i + 1] if i + 1 < len(src) else "\n"
    return before in " \t\n" and after in " \t\r\n"

blocks, depth, line, i, n = [], 0, 1, 0, len(src)
quote, head, head_line, start = None, "", None, None
while i < n:
    c = src[i]
    if quote:
        if c == "\\" and quote == '"':
            if i + 1 < n and src[i + 1] == "\n":
                line += 1
            i += 2
            continue
        if c == "\n":
            line += 1
        if c == quote:
            quote = None
        if depth == 0:
            head += c
        i += 1
        continue
    if c == "#" and (i == 0 or src[i - 1] in " \t\n"):
        while i < n and src[i] != "\n":
            i += 1
        continue
    if c in "\"`":
        quote = c
        if depth == 0:
            head += c
        i += 1
        continue
    if c == "\n":
        if depth == 0 and head.strip() and not head.rstrip().endswith(","):
            # a top-level line with no block: import, a lone directive, ...
            blocks.append({"kind": "statement", "start": head_line, "end": line,
                           "header": head.strip()})
            head, head_line = "", None
        line += 1
        i += 1
        continue
    if c == "{" and standalone(i):
        if depth == 0:
            start = head_line or line
            hdr = head.strip()
            head, head_line = "", None
            cur = {"start": start, "header": hdr}
        depth += 1
        i += 1
        continue
    if c == "}" and standalone(i) and depth > 0:
        depth -= 1
        if depth == 0:
            cur["end"] = line
            rest = src[i + 1:].split("\n", 1)[0]
            cur["clean"] = not rest.strip() or rest.strip().startswith("#")
            blocks.append(cur)
        i += 1
        continue
    if depth == 0:
        if not head.strip() and c not in " \t\r":
            head_line = line
        head += c
    i += 1

out, prev_end = [], 0
for b in blocks:
    floor, prev_end = prev_end, b["end"]
    if "kind" in b:
        continue
    h = b["header"]
    if h == "":
        b["kind"] = "global"
    elif h.startswith("("):
        b["kind"] = "snippet"
    elif h.startswith("&("):
        b["kind"] = "route"
    else:
        b["kind"] = "site"
    b["domain"], b["importable"], b["reason"], b["duplicate"] = "", False, "", False
    if b["kind"] == "site":
        hosts = []
        for a in re.split(r"[,\s]+", h):
            if not a:
                continue
            a = re.sub(r"^[a-z]+://", "", a).split("/", 1)[0]
            a = re.sub(r":\d+$", "", a)
            hosts.append(a.lower())
        doms = [x for x in hosts if RE_DOM.match(x)]
        if not doms:
            b["reason"] = "no domain name (port, IP, localhost or wildcard)"
        else:
            b["domain"] = doms[0]
            if not b.get("clean"):
                b["reason"] = "shares a line with other config"
            else:
                if os.path.exists(os.path.join(sites_dir, doms[0] + ".caddy")):
                    # defined twice: only 'import --replace <domain>' moves it
                    b["reason"] = "already managed in sites.d"
                    b["duplicate"] = True
                else:
                    b["importable"] = True
                # comments sitting right on top of the block travel with it
                while b["start"] - 1 > floor and lines[b["start"] - 2].lstrip().startswith("#") \
                        and not lines[b["start"] - 2].lstrip().startswith("# ---"):
                    b["start"] -= 1
    b["text"] = "\n".join(lines[b["start"] - 1:b["end"]])
    b.pop("clean", None)
    out.append(b)

if mode == "json":
    print(json.dumps(out))
else:
    for b in out:
        print("\t".join([b["kind"], str(b["start"]), str(b["end"]),
                         b["domain"] or "-", "1" if b["importable"] else "0",
                         b["header"].replace("\t", " ") or "{ global }",
                         b["reason"] or "-", "1" if b["duplicate"] else "0"]))
CADDYFILE_SCAN_PY
}

cmd_import() {
	need_root import
	local mode="move" all=0 want=() d replace=0
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--list)   mode="list"; shift ;;
			--replace) replace=1;  shift ;;
			--json)   mode="json"; shift ;;
			--all)    all=1;       shift ;;
			--yes|-y) ASSUME_YES=1; shift ;;
			-*) die "unknown option: $1" ;;
			*)  want+=("${1,,}"); shift ;;
		esac
	done
	[[ -f "$CADDYFILE" ]] || die "$CADDYFILE not found"
	have python3 || die "python3 is required to read the Caddyfile"

	if [[ "$mode" == json ]]; then caddyfile_scan json; return; fi

	local rows=() kind s e dom imp header reason dup
	mapfile -t rows < <(caddyfile_scan tsv)

	if [[ "$mode" == list ]]; then
		hdr "Blocks in $CADDYFILE"
		local any=0
		for r in "${rows[@]}"; do
			IFS=$'\t' read -r kind s e dom imp header reason dup <<<"$r"
			[[ "$kind" == site ]] || continue
			any=1
			if [[ "$imp" == 1 ]]; then ok "$header  (lines $s-$e) - can be imported"
			elif [[ "$dup" == 1 ]]; then
				warn "$header  (lines $s-$e) - also defined in $(site_file "$dom")"
				dim "keep this one with:  $SELF_NAME import $dom --replace"
			else dim "$header  (lines $s-$e) - stays: $reason"; fi
		done
		[[ $any -eq 1 ]] || info "no site blocks in the Caddyfile itself"
		return 0
	fi

	# pick what to move
	local pick=() found
	for r in "${rows[@]}"; do
		IFS=$'\t' read -r kind s e dom imp header reason dup <<<"$r"
		[[ "$kind" == site ]] || continue
		# A block that duplicates a managed site only moves when asked for by
		# name with --replace: it overwrites the managed copy.
		if [[ "$imp" != 1 ]]; then
			[[ $replace -eq 1 && "$dup" == 1 && " ${want[*]:-} " == *" $dom "* ]] || continue
		fi
		if [[ ${#want[@]} -gt 0 ]]; then
			found=0
			for d in "${want[@]}"; do [[ "$d" == "$dom" ]] && found=1; done
			[[ $found -eq 1 ]] || continue
		fi
		pick+=("$s|$e|$dom|$header")
	done
	for d in ${want[@]+"${want[@]}"}; do
		printf '%s\n' "${pick[@]}" | grep -q "|$d|" \
			|| die "$d is not an importable block in $CADDYFILE  (see: $SELF_NAME import --list)"
	done
	if [[ ${#pick[@]} -eq 0 ]]; then
		info "nothing to import - every domain block is already managed"
		return 0
	fi

	hdr "Importing from $CADDYFILE"
	local p
	for p in "${pick[@]}"; do dim "${p##*|}"; done
	echo
	dim "Each block moves unchanged into $SITES_DIR/<domain>.caddy, so what"
	dim "Caddy serves stays the same - it just shows up in 'list' and the panel."
	if [[ ${#want[@]} -eq 0 && $all -eq 0 ]]; then
		ask "Import these ${#pick[@]} site(s)?" y || { info "cancelled"; return 0; }
	fi

	grep -qF "$SITES_DIR" "$CADDYFILE" || die "import line missing. Run: $SELF_NAME install"
	mkdir -p "$SITES_DIR"

	local bak="${CADDYFILE}.bak.$(date +%Y%m%d-%H%M%S)"
	cp -p "$CADDYFILE" "$bak"

	local f ranges="" written=" "
	for p in "${pick[@]}"; do
		IFS='|' read -r s e dom header <<<"$p"
		f="$(site_file "$dom")"
		# A domain often has more than one block - "x.com {" plus an
		# "http://x.com {" redirect. They all belong in the same file, so
		# every block after the first is appended, never written over it.
		if [[ "$written" == *" $dom "* ]]; then
			{ echo; sed -n "${s},${e}p" "$CADDYFILE"; } >> "$f"
			ranges+="$s-$e "
			continue
		fi
		written+="$dom "
		if [[ -f "$f" ]]; then
			warn "replacing the managed copy of $dom with the Caddyfile block"
			stage_edit "$f"
		else
			stage_new "$f"
		fi
		{
			echo "# imported by $SELF_NAME from $CADDYFILE on $(date +%F)"
			sed -n "${s},${e}p" "$CADDYFILE"
		} > "$f"
		chown "root:$(caddy_group)" "$f" 2>/dev/null || true
		chmod 0644 "$f"
		ranges+="$s-$e "
	done

	local tmp; tmp="$(mktemp)"
	awk -v r="$ranges" '
		BEGIN { n = split(r, a, " "); for (k = 1; k <= n; k++) { split(a[k], b, "-"); S[k] = b[1]; E[k] = b[2] } }
		{ for (k = 1; k <= n; k++) if (NR >= S[k] && NR <= E[k]) next; print }
	' "$CADDYFILE" | cat -s > "$tmp"
	stage_edit "$CADDYFILE"
	write_inplace "$CADDYFILE" "$tmp"

	hdr "Applying"
	apply
	for dom in $written; do
		ok "$dom -> $(site_file "$dom")"
	done
	dim "backup of the old Caddyfile: $bak"
}

# put <domain> <file> - replace a site's config with hand-written text.
# Validated and reloaded like everything else, rolled back if Caddy objects.
cmd_put() {
	need_root put
	local domain="${1:-}" src="${2:-}"
	valid_domain "$domain" || die "invalid domain: $domain"
	[[ -f "$src" ]] || die "no such file: $src"
	grep -q '[^[:space:]]' "$src" || die "refusing to write an empty config"
	grep -qF "$SITES_DIR" "$CADDYFILE" || die "import line missing. Run: $SELF_NAME install"

	local f; f="$(site_file "$domain")"
	local tmp; tmp="$(mktemp)"
	{
		# Mark hand-edited files, so the panel knows the form cannot express them.
		grep -qE '^# (imported by|custom config)' "$src" \
			|| echo "# custom config - edited by hand in $SELF_NAME"
		cat "$src"
	} > "$tmp"

	hdr "Saving $domain"
	if [[ -f "$f" ]]; then
		stage_edit "$f"
		write_inplace "$f" "$tmp"
	else
		mkdir -p "$SITES_DIR"
		install -m 0644 "$tmp" "$f"; rm -f "$tmp"
		chown "root:$(caddy_group)" "$f" 2>/dev/null || true
		stage_new "$f"
	fi
	apply
	ok "$domain saved -> $f"
}

# =============================================================================
#  Activity log
#
#  Every command that changes something leaves one JSON line in ACTIVITY_LOG:
#  when, who, from where (cli or panel), what it printed, and a unified diff
#  of every file it touched. The panel shows it as its change history.
# =============================================================================
ACTIVITY_LOG="/var/log/smart-caddy/activity.jsonl"
ACTIVITY_DIFF=""

# Record what this apply changed. Must run before clear_stage drops the backups.
activity_diff() {
	[[ -n "$ACTIVITY_DIFF" ]] || return 0
	local f e p b
	for e in "${_rb_old[@]:-}"; do
		[[ -z "$e" ]] && continue
		p="${e%%|*}"; b="${e##*|}"
		if [[ -e "$p" ]]; then diff -u --label "a$p" --label "b$p" "$b" "$p"
		else                   diff -u --label "a$p" --label "/dev/null" "$b" /dev/null; fi
	done >> "$ACTIVITY_DIFF" 2>/dev/null || true
	for f in "${_rb_new[@]:-}"; do
		[[ -n "$f" && -e "$f" ]] || continue
		diff -u --label "/dev/null" --label "b$f" /dev/null "$f"
	done >> "$ACTIVITY_DIFF" 2>/dev/null || true
}

activity_begin() {
	[[ $EUID -eq 0 ]] && have python3 && have tee || return 0
	ACTIVITY_CMD="$*"
	ACTIVITY_OUT="$(mktemp)"; ACTIVITY_DIFF="$(mktemp)"
	# Copy everything printed into a file as well, so the log keeps the output.
	exec 3>&1 4>&2
	exec > >(tee -a "$ACTIVITY_OUT") 2>&1
	ACTIVITY_TEE=$!
	trap 'activity_end $?' EXIT
}

activity_end() {
	local rc="$1"
	trap - EXIT
	exec 1>&3 2>&4 3>&- 4>&-
	wait "$ACTIVITY_TEE" 2>/dev/null || sleep 0.3
	mkdir -p "$(dirname "$ACTIVITY_LOG")"
	ACT_RC="$rc" ACT_CMD="$ACTIVITY_CMD" ACT_SRC="${SMART_CADDY_SOURCE:-cli}" \
	ACT_WHO="${SMART_CADDY_ACTOR:-${SUDO_USER:-$(id -un)}}" \
	python3 - "$ACTIVITY_OUT" "$ACTIVITY_DIFF" "$ACTIVITY_LOG" <<'ACTIVITY_PY' 2>/dev/null || true
import json, os, re, sys, time
out = re.sub(r"\x1b\[[0-9;]*m", "", open(sys.argv[1], errors="replace").read())
diff = open(sys.argv[2], errors="replace").read()
ent = {"ts": int(time.time()), "src": os.environ["ACT_SRC"], "who": os.environ["ACT_WHO"],
       "cmd": os.environ["ACT_CMD"], "ok": os.environ["ACT_RC"] == "0",
       "out": out[-20000:], "diff": diff[:60000]}
path = sys.argv[3]
try:
    lines = open(path).read().splitlines()[-499:]
except OSError:
    lines = []
lines.append(json.dumps(ent))
tmp = path + ".tmp"
with open(tmp, "w") as fh:
    fh.write("\n".join(lines) + "\n")
os.chmod(tmp, 0o600)
os.replace(tmp, path)
ACTIVITY_PY
	rm -f "$ACTIVITY_OUT" "$ACTIVITY_DIFF"
	exit "$rc"
}

# --- embedded panel source ---------------------------------------------------
# The web panel's Python, carried inside this script so a single downloaded
# file is enough. A standalone smart_caddy_ui.py, if present, wins over this.
ui_payload() {
cat <<'SMART_CADDY_UI_PY_PAYLOAD'
#!/usr/bin/env python3
"""
smart-caddy web panel

A tiny stdlib-only HTTP server that drives the smart-caddy CLI.
Binds to localhost only; Caddy puts it on a domain and handles auth and TLS.

    smart-caddy panel caddy.example.com

Reads site definitions straight from /etc/caddy/sites.d/, and shells out to
smart-caddy for anything that changes state, so there is exactly one code path
that writes config.
"""
import base64
import hashlib
import hmac
import json
import os
import re
import secrets
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from http.cookies import SimpleCookie
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from urllib.parse import parse_qs, urlparse

HOST = os.environ.get("SMART_CADDY_UI_HOST", "127.0.0.1")
PORT = int(os.environ.get("SMART_CADDY_UI_PORT", "9797"))
# "/secret" when the panel shares a site under a hidden path; Caddy passes it on
BASE = "/" + os.environ.get("SMART_CADDY_UI_BASE", "").strip("/")
SITES_DIR = os.environ.get("SMART_CADDY_SITES", "/etc/caddy/sites.d")
CLI = shutil.which("smart-caddy") or "/usr/local/bin/smart-caddy"
CONF = "/etc/smart-caddy.conf"
AUTH_FILE = os.environ.get("SMART_CADDY_PANEL_AUTH", "/etc/smart-caddy-panel.json")
ACTIVITY_LOG = os.environ.get("SMART_CADDY_ACTIVITY", "/var/log/smart-caddy/activity.jsonl")
CHANGES_RE = re.compile(rb"^# --- changes .*?^# --- end of changes ---", re.M | re.S)


def parse_changes(data, limit=2):
    """The changes block of a smart-caddy script: [{v, date, en: [..], fa: [..]}], newest first."""
    m = CHANGES_RE.search(data or b"")
    out = []
    if not m:
        return out
    cur = None
    for line in m.group(0).decode("utf-8", "replace").splitlines()[1:-1]:
        t = line[1:].strip() if line.startswith("#") else ""
        mv = re.match(r"v(\S+)\s*\|\s*(\S+)$", t)
        if mv:
            cur = {"v": mv.group(1), "date": mv.group(2), "en": [], "fa": []}
            out.append(cur)
        elif cur and t[:3] in ("en:", "fa:"):
            cur[t[:2]].append(t[3:].strip())
    return out[:limit]


def vtuple(v):
    return tuple(int(x) for x in re.findall(r"\d+", v or ""))


def _installed():
    try:
        with open("/usr/local/bin/smart-caddy", "rb") as fh:
            return fh.read()
    except OSError:
        return b""


_SELF = _installed()
_mv = re.search(rb'^VERSION="([^"]+)"', _SELF, re.M)
VERSION = _mv.group(1).decode() if _mv else "?"
CHANGES = parse_changes(_SELF, 2)

COOKIE = "sc_session"
SESSION_HOURS = 12
PBKDF2_ROUNDS = 240_000

# --- strict input validation: every value below reaches a subprocess argv ----
RE_DOMAIN = re.compile(r"^(?=.{1,253}$)([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$")
# A backend can be a port, a host:port, a URL, a directory to serve, another
# site to proxy, or a redirect. Mirrors classify_target() in the shell script.
RE_PORT     = re.compile(r"^[0-9]{1,5}$")
RE_HOSTPORT = re.compile(r"^[a-zA-Z0-9.\-]{1,253}:[0-9]{1,5}$")
RE_URL      = re.compile(r"^(https?|h2c)://[a-zA-Z0-9.\-]{1,253}(:[0-9]{1,5})?(/[A-Za-z0-9._~\-/]*)?$")
RE_DIR      = re.compile(r"^/[A-Za-z0-9._\-/]{0,255}$")
RE_REDIR    = re.compile(r"^redirect:https?://[A-Za-z0-9.\-]{1,253}(:[0-9]{1,5})?(/[A-Za-z0-9._~\-/]*)?$")
RE_RESPOND  = re.compile(r"^respond:[1-5][0-9]{2}$")
RE_PATH   = re.compile(r"^/[A-Za-z0-9._~\-/]{0,200}$")
RE_HOST_H = re.compile(r"^[A-Za-z0-9.\-]{1,253}$")
RE_ROUTE  = re.compile(r"^/[A-Za-z0-9._~\-/*]{0,200}$")


def front_ip():
    try:
        with open(CONF) as fh:
            m = re.search(r'^FRONT_IP="([^"]*)"', fh.read(), re.M)
            return m.group(1) if m else ""
    except OSError:
        return ""


def cert_expiry(path):
    try:
        out = subprocess.run(["openssl", "x509", "-in", path, "-noout", "-enddate"],
                             capture_output=True, text=True, timeout=5)
        if out.returncode == 0:
            return out.stdout.strip().split("=", 1)[1]
    except Exception:
        pass
    return None


CADDY_CERTS = "/var/lib/caddy/.local/share/caddy/certificates"


def caddy_cert_file(domain):
    """The certificate Caddy holds for a domain, from any issuer (Let's Encrypt,
    ZeroSSL, ...). With more than one, the newest wins - the one Caddy serves.
    Caddy renews it in place, so other programs (x-ui, Xray) can point at it."""
    best, best_t = "", -1.0
    try:
        issuers = os.listdir(CADDY_CERTS)
    except OSError:
        return ""
    for iss in issuers:
        f = os.path.join(CADDY_CERTS, iss, domain, domain + ".crt")
        try:
            t = os.path.getmtime(f)
        except OSError:
            continue
        if t > best_t:
            best, best_t = f, t
    return best


CF_ENV = "/etc/smart-caddy-cloudflare.env"
CF_CACHE = {"t": 0, "module": False}
# Does Cloudflare still accept the saved token? Asked in the background every
# 30 minutes (and at once when the token changes); None = not known yet.
CF_TOK = {"t": 0, "hint": "", "valid": None, "busy": False}


def cf_token_refresh(token, hint):
    ok, why = cf_check_token(token)
    valid = True if ok else (False if str(why).startswith("Cloudflare refused") else None)
    if CF_TOK["hint"] == hint:
        CF_TOK.update(valid=valid, t=time.time())
    CF_TOK["busy"] = False


def cf_state():
    """Cloudflare DNS readiness for the panel. 'caddy list-modules' is slow-ish,
    so its answer is cached for a minute."""
    now = time.time()
    if now - CF_CACHE["t"] > 60:
        try:
            out = subprocess.run(["caddy", "list-modules"], capture_output=True, text=True, timeout=10)
            CF_CACHE["module"] = "dns.providers.cloudflare" in out.stdout.split()
        except Exception:
            CF_CACHE["module"] = False
        CF_CACHE["t"] = now
    hint = token = ""
    try:
        with open(CF_ENV) as fh:
            m = re.search(r"^CF_API_TOKEN=(\S+)", fh.read(), re.M)
            if m:
                token = m.group(1)
                hint = "..." + token[-4:]
    except OSError:
        pass
    if hint != CF_TOK["hint"]:
        CF_TOK.update(hint=hint, valid=None, t=0)
    if token and not CF_TOK["busy"] and now - CF_TOK["t"] > 1800:
        CF_TOK.update(busy=True, t=now)
        threading.Thread(target=cf_token_refresh, args=(token, hint), daemon=True).start()
    return {"module": CF_CACHE["module"], "token": bool(hint), "hint": hint,
            "valid": CF_TOK["valid"] if token else None}


def cf_check_token(token):
    """Ask Cloudflare whether the token works. -> (True, [zones]) or (False, why)"""
    import urllib.request
    import urllib.error
    req = urllib.request.Request("https://api.cloudflare.com/client/v4/zones?per_page=50",
                                 headers={"Authorization": "Bearer " + token,
                                          "User-Agent": "smart-caddy"})
    try:
        with urllib.request.urlopen(req, timeout=15) as r:
            js = json.load(r)
    except urllib.error.HTTPError as exc:
        return False, f"Cloudflare refused the token (HTTP {exc.code})"
    except Exception as exc:
        return False, f"api.cloudflare.com is unreachable from this server: {exc}"
    if not js.get("success"):
        return False, "Cloudflare refused the token"
    return True, [z.get("name", "") for z in js.get("result") or []]


# Directives the form knows how to write back. Anything else at site level is
# kept word for word as "extra lines"; inside a proxy block it would be lost.
FORM_TOP = {"bind", "encode", "tls", "reverse_proxy", "handle", "root",
            "file_server", "redir", "@app", "respond"}
FORM_PROXY = {"header_up", "transport", "tls_insecure_skip_verify", "versions",
              "flush_interval"}
STD_HEADERS = {"X-Real-IP", "X-Forwarded-Proto", "X-Forwarded-Port", "X-Forwarded-For"}


def parse_site(text):
    """Turn a site file back into the fields of the add/edit form.

    Line based, which is how smart-caddy and nearly every hand-written
    Caddyfile lay a site out. Site-level directives the form does not know go
    to "extra" (kept as they are); "unknown" lists what saving from the form
    would drop."""
    info = {"target": "", "routes": [], "paths": [], "strict_path": False,
            "path_open": not bool(re.search(r"^\s*# openable:\s*0\s*$", text, re.M)),
            "path_label": (re.search(r"^\s*# openable-name:[ \t]*(.+?)[ \t]*$", text, re.M).group(1).strip()[:40]
                           if re.search(r"^\s*# openable-name:[ \t]*(.+?)[ \t]*$", text, re.M) else ""),
            "host_header": "", "insecure": False, "nobuffer": False,
            "behind_xray": "behind an Xray fallback" in text, "listen_port": "",
            "no_tls": False, "form_ok": True, "unknown": [], "extra": "",
            "custom": False, "sni_fallback": ""}
    # the listener for Xray's fallback is rebuilt from the site on every
    # change (see sni_fallback_sync), so it is not part of what the form edits
    m = re.search(r"\n*" + re.escape(SNIFB_BEGIN) + r".*?" + re.escape(SNIFB_END) + r"\n?", text, re.S)
    if m:
        p = re.search(r"^http://\S+?:(\d+)\s*\{", m.group(0), re.M)
        info["sni_fallback"] = p.group(1) if p else ""
        text = text[:m.start()] + "\n" + text[m.end():]
    m = re.search(r"^\s*(?:@app path|# app base path:)\s+(.+)$", text, re.M)
    if m:
        for tok in m.group(1).split():
            if not tok.endswith("/*") and tok not in info["paths"]:
                info["paths"].append(tok)
    info["strict_path"] = "@app path" in text

    # the plain "http://name { bind ...; redir https://{host}{uri} }" block
    # written next to a site behind a front proxy belongs to that site
    text = re.sub(r"\n?(#[^\n]*\n)?http://[^\s,{]+(?:,\s*http://[^\s,{]+)*\s*\{\s*(bind\s+\S+\s*)?"
                  r"redir\s+https://\{host\}\{uri\}(\s+permanent)?\s*\}\s*", "\n", text)
    # The form edits the first block. Any other block of the file (an own
    # http:// side, a second listener...) is kept word for word, with the
    # comment lines right above it.
    main, rest, pend, depth, nblk = [], [], [], 0, 0
    for raw in text.splitlines():
        s = raw.strip()
        if depth == 0 and (not s or s.startswith("#")):
            pend.append(raw)
            continue
        if depth == 0:
            nblk += 1
            (main if nblk == 1 else rest).extend(pend)
            pend = []
        (main if nblk == 1 else rest).append(raw)
        if s and not s.startswith("#"):
            if s == "}":
                depth = max(0, depth - 1)
            elif s.split()[-1] == "{":
                depth += 1
    (rest if rest else main).extend(pend)
    text = "\n".join(main)
    info["blocks"] = "\n".join(rest).strip("\n")
    first = next((l.strip() for l in main if l.strip() and not l.strip().startswith("#")), "")
    names = [re.sub(r"^https?://", "", w.rstrip(",")).split(":")[0]
             for w in first.rstrip("{").replace(",", " ").split()]
    info["aliases"] = [n for n in names[1:] if n]
    saw_encode = False
    stack = []          # open blocks, as (directive, argument)
    handle = None       # path of the handle block we are in ("" = catch-all)
    blocks = http_blocks = 0
    kinds = {}          # route path -> type the panel chose ("# route: /p (ws,inb)")
    roles = {}          # route path -> explicit "open" or "inb"
    disabled_rts = set()
    rewrites = {}       # route path -> internal uri replace target
    labels = {}         # route path -> optional display name ("# route: /p (web,open) | Panel")
    for m in re.finditer(r"^\s*# route: (\S+)(?: \((ws|web|h2c)(?:,(open|inb))?(?:,(off))?\))?(?:\s*\|\s*(.+?))?\s*$", text, re.M):
        if m.group(2):
            kinds[m.group(1)] = m.group(2)
        if m.group(3):
            roles[m.group(1)] = m.group(3)
        if m.group(4):
            disabled_rts.add(m.group(1))
        if m.group(5):
            labels[m.group(1)] = m.group(5).strip()[:40]
    extra = []          # site-level lines the form does not know
    cap = None          # stack depth while such a block is being copied
    in_extra = False    # between the "# extra lines" markers the panel wrote

    def body_target(words):
        d = words[0]
        if d == "reverse_proxy" and len(words) > 1 and words[1] != "{":
            return words[1]
        if d == "root" and len(words) > 2:
            return words[2]
        if d == "redir" and len(words) > 1:
            return "redirect:" + re.sub(r"\{uri\}$", "", words[1])
        if d == "respond" and len(words) == 2 and RE_RESPOND.match("respond:" + words[1]):
            return "respond:" + words[1]
        return None

    def route(path, target, disabled=False):
        rl = roles.get(path)
        info["routes"].append({"path": path, "target": target,
                               "kind": "h2c" if target.startswith("h2c://")
                               else kinds.get(path, "web"),
                               "openable": True if rl == "open" else (False if rl == "inb" else None),
                               "disabled": bool(disabled or path in disabled_rts),
                               "label": labels.get(path, ""),
                               "rewrite": rewrites.get(path, "")})

    # Parse disabled route blocks commented with "# off: " so they stay visible in the panel.
    off_handle = None
    off_depth = 0
    for raw in text.splitlines():
        s = raw.strip()
        if not s.startswith("# off:"):
            if off_handle is not None and not s.startswith("# route:"):
                off_handle = None
                off_depth = 0
            continue
        inner = s[6:].strip()
        if not inner:
            continue
        iw = inner.split()
        if off_handle is None:
            if iw[0] == "handle" and len(iw) >= 3 and iw[1].startswith("/") and iw[-1] == "{":
                off_handle = iw[1]
                off_depth = 1
            continue
        if inner == "}":
            off_depth -= 1
            if off_depth <= 0:
                off_handle = None
                off_depth = 0
            continue
        if off_depth == 1:
            if iw[0] == "uri" and len(iw) >= 4 and iw[1] == "replace":
                rewrites[off_handle] = iw[3]
                continue
            t = body_target(iw)
            if t is not None:
                route(off_handle, t, disabled=True)
        if iw[-1] == "{":
            off_depth += 1

    for raw in text.splitlines():
        line = raw.strip()
        if cap is not None:
            # inside an unknown block: copy everything, comments included
            extra.append(raw[1:] if raw.startswith("\t") else raw.strip())
            if line and not line.startswith("#"):
                if line == "}":
                    stack.pop()
                elif line.split()[-1] == "{":
                    stack.append(("extra", ""))
            if len(stack) == cap:
                cap = None
            continue
        if line == "# extra lines (kept as they are)":
            in_extra = True
        elif line == "# end of extra lines":
            in_extra = False
        if not line or line.startswith("#"):
            continue
        words = line.split()
        if line == "}":
            if stack:
                d, _ = stack.pop()
                if d == "handle":
                    handle = None
            continue
        opens = words[-1] == "{"
        depth = len(stack)
        if depth == 0:
            addr = words[0]
            blocks += 1
            if addr.startswith("http://"):
                http_blocks += 1
                mp = re.match(r"http://[^:/]+:(\d+)", addr)
                if mp:
                    info["listen_port"] = mp.group(1)
            if opens:
                stack.append(("site", addr))
            continue
        d = words[0]
        parent = stack[-1][0]
        if parent in ("site", "handle"):
            if parent == "site" and (in_extra or d not in FORM_TOP):
                # kept word for word, with its block if it has one
                extra.append(raw[1:] if raw.startswith("\t") else line)
                if opens:
                    cap = depth
                    stack.append(("extra", ""))
                continue
            if d == "encode" and parent == "site":
                saw_encode = True
            if parent == "handle" and d == "uri" and len(words) >= 4 and words[1] == "replace":
                if handle:
                    rewrites[handle] = words[3]
                continue
            if d not in FORM_TOP:
                info["unknown"].append(d)
            elif d == "reverse_proxy" and parent == "site" and len(words) > 2 \
                    and words[1].startswith("/") and words[2] != "{":
                # "reverse_proxy /sub/* 127.0.0.1:2096" - a route written by hand
                route(words[1], words[2])
            elif d == "handle":
                arg = words[1] if len(words) > 2 else ""
                if arg.startswith("/") or arg in ("", "@app"):
                    handle = "" if arg in ("", "@app") else arg
                else:
                    info["unknown"].append("handle " + arg)
            else:
                t = body_target(words)
                if t:
                    if handle:
                        route(handle, t)
                    elif not info["target"]:
                        info["target"] = t
        elif parent == "reverse_proxy":
            if d not in FORM_PROXY:
                info["unknown"].append(d)
            elif d == "header_up" and len(words) > 2:
                if words[1] == "Host":
                    if words[2] != "{host}" and not handle:
                        info["host_header"] = words[2]
                elif words[1] not in STD_HEADERS:
                    info["unknown"].append("header_up " + words[1])
            elif d == "flush_interval":
                # implied by an Xray (h2c) route, not the panel option
                if not stack[-1][1].startswith("h2c://"):
                    info["nobuffer"] = True
        elif parent == "transport":
            if d == "tls_insecure_skip_verify":
                info["insecure"] = True
            elif d not in FORM_PROXY:
                info["unknown"].append(d)
        if opens:
            stack.append((d, words[1] if len(words) > 2 else ""))
    # plain HTTP only when every block is http:// (an "https + http redirect"
    # pair is an HTTPS site); and the form writes one block, so a file with
    # several would lose the others if saved from it
    info["no_tls"] = blocks > 0 and http_blocks == blocks and not info["behind_xray"]
    if blocks > 1:
        info["unknown"].append("several site blocks")
    # the form writes "encode" unless an Xray (h2c) stream is involved
    h2c = info["target"].startswith("h2c://") or any(r["target"].startswith("h2c://") for r in info["routes"])
    info["no_encode"] = blocks > 0 and not saw_encode and not h2c
    # A remote site gets its own name as Host automatically, so that one is
    # implied by the target rather than chosen; only a forced value is shown.
    th = re.sub(r"^[a-z]+://", "", info["target"]).split("/")[0].rsplit(":", 1)[0]
    if info["host_header"] and info["host_header"] == th and RE_DOMAIN.match(th):
        info["host_header"] = ""
    while extra and not extra[-1].strip():
        extra.pop()
    info["extra"] = "\n".join(extra)
    if not info["target"]:
        # no main backend: fine when the extra lines serve the site
        info["target"] = "" if info["extra"] else "?"
    info["form_ok"] = not info["unknown"] and info["target"] != "?"
    info["custom"] = bool(info["extra"] or info["unknown"] or info["blocks"])
    return info


XUI_DB = "/etc/x-ui/x-ui.db"
UPDATE_URL = os.environ.get("SMART_CADDY_URL",
    "https://github.com/Plus98ir/Smart-Caddy/releases/latest/download/smart_caddy.sh")
INSTALLED = "/usr/local/bin/smart-caddy"


def reality_state():
    r = run_cli(["reality", "status"], timeout=30)
    try:
        return json.loads(r.get("out", "").strip().splitlines()[-1])
    except (ValueError, IndexError):
        return {"xui": os.path.isfile(XUI_DB), "error": r.get("out", "")}


def reality_watch():
    """Keep DNSGuard's SNI_PASS in step with x-ui: a Reality made, renamed or
    deleted in x-ui is on (or off) :443 within a minute, with no hand edits."""
    while True:
        time.sleep(60)
        try:
            if not os.path.isfile(XUI_DB):
                continue
            chk = subprocess.run([CLI, "reality", "sync", "--check"], capture_output=True, timeout=60)
            if chk.returncode == 3:
                run_cli(["reality", "sync"], timeout=120, actor="auto")
        except Exception:
            pass


def update_check():
    """Is the published build different from the installed one? Content, not
    the version string - a fixed build is often re-published under the same one."""
    # curl, like 'smart-caddy update' itself: urllib was handed a stale copy
    # by GitHub's asset CDN while curl got the current one
    try:
        r = subprocess.run(["curl", "-fsSL", "--max-time", "30", UPDATE_URL],
                           capture_output=True, timeout=40)
    except Exception as exc:
        return {"ok": False, "out": f"could not reach the release: {exc}"}
    if r.returncode != 0:
        return {"ok": False, "out": "could not reach the release: " + r.stderr.decode(errors="replace").strip()}
    new = r.stdout
    if b"smart-caddy" not in new or not new.startswith(b"#!"):
        return {"ok": False, "out": "what came back is not a smart-caddy script"}
    try:
        with open(INSTALLED, "rb") as fh:
            cur = fh.read()
    except OSError:
        cur = b""
    m = re.search(rb'^VERSION="([^"]+)"', new, re.M)
    new_ch = parse_changes(new, 2)
    news = [c for c in new_ch if vtuple(c["v"]) > vtuple(VERSION)]
    if not news and new != cur and new_ch and new_ch[0]["v"] == VERSION:
        cur0 = CHANGES[0] if CHANGES and CHANGES[0]["v"] == VERSION else {"en": [], "fa": []}
        en_diff = [x for x in new_ch[0]["en"] if x not in cur0["en"]]
        fa_diff = [x for x in new_ch[0]["fa"] if x not in cur0["fa"]]
        if en_diff or fa_diff:
            news = [{"v": new_ch[0]["v"], "date": new_ch[0]["date"], "en": en_diff, "fa": fa_diff}]
    return {"ok": True, "available": new != cur, "installed": VERSION,
            "latest": m.group(1).decode() if m else "?",
            "news": news,
            "installed_build": hashlib.sha256(cur).hexdigest()[:12],
            "latest_build": hashlib.sha256(new).hexdigest()[:12]}


def start_update(actor, args=("update",)):
    """Run the CLI in its own systemd unit: 'update' restarts this very panel
    and 'sni enable' restarts Caddy, which this request travels through - a
    child of the panel's service would be killed with it."""
    unit = f"smart-caddy-{args[0]}-{int(time.time())}"
    cmd = ["systemd-run", "--unit", unit, "--collect", "--quiet",
           "--setenv=SMART_CADDY_SOURCE=panel", f"--setenv=SMART_CADDY_ACTOR={actor}",
           CLI] + list(args)
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=20)
    except Exception as exc:
        return str(exc)
    return "" if r.returncode == 0 else (r.stderr or r.stdout or "systemd-run failed").strip()


def xui_settings():
    """x-ui / 3x-ui on this server, turned into what the add form needs.
    Read-only; None when there is no x-ui here."""
    if not os.path.isfile(XUI_DB):
        return None
    try:
        import sqlite3
        con = sqlite3.connect(f"file:{XUI_DB}?mode=ro", uri=True, timeout=3)
        rows = dict(con.execute("select key, value from settings").fetchall())
        con.close()
    except Exception:
        return None

    def g(k, d=""):
        return str(rows.get(k) or d).strip()

    def backend(port, cert):
        # x-ui with its own certificate speaks HTTPS on that port
        return f"https://127.0.0.1:{port}" if cert else port

    def slash(v, d):
        v = "/" + (v or d).strip("/")
        return v if v == "/" else v + "/"

    web_port, web_cert = g("webPort", "2053"), g("webCertFile")
    base = slash(g("webBasePath"), "/")
    out = {"target": backend(web_port, web_cert), "path": base.rstrip("/"),
           "web_port": web_port, "web_cert": bool(web_cert), "web_listen": g("webListen"),
           "routes": [], "sub": None}
    if g("subEnable", "true") == "true":
        sub_port, sub_cert = g("subPort", "2096"), g("subCertFile")
        paths = [slash(g("subPath"), "/sub/")]
        if g("subJsonEnable") == "true":
            paths.append(slash(g("subJsonPath"), "/json/"))
        if sub_port != web_port:
            out["routes"] = [{"path": sp + "*", "target": backend(sub_port, sub_cert), "kind": "web"}
                             for sp in paths]
        out["sub"] = {"port": sub_port, "path": paths[0], "cert": bool(sub_cert),
                      "listen": g("subListen"), "uri": g("subURI")}
    return out


SNIFB_BEGIN = "# --- xray fallback listener (smart-caddy) ---"
SNIFB_END = "# --- end of xray fallback listener ---"
SNI_PASS_FILE = "/etc/smart-caddy-sni.conf"
CADDYFILE = os.environ.get("SMART_CADDY_CADDYFILE", "/etc/caddy/Caddyfile")
DNSGUARD_ENV = "/opt/dnsguard/.env"


def sni_routes():
    """name -> 127.0.0.1:port for names the router in front of Caddy hands to
    another program (Xray) instead of Caddy - like sni_routes_all()."""
    raw = []
    try:
        cf = open(CADDYFILE).read()
    except OSError:
        cf = ""
    if "# --- smart-caddy SNI router" in cf:
        try:
            raw = open(SNI_PASS_FILE).read().split()
        except OSError:
            pass
    elif re.search(r"^\s*https_port\s+(?!443\b)\d+", cf, re.M):
        try:
            m = re.search(r"^SNI_PASS=(.*)$", open(DNSGUARD_ENV).read(), re.M)
            raw = m.group(1).replace(" ", "").split(",") if m else []
        except OSError:
            pass
    out = {}
    for part in raw:
        n, _, t = part.partition("=")
        if n and re.fullmatch(r"127\.0\.0\.1:\d{1,5}", t):
            out.setdefault(n.lower(), t)
    return out


def direct_routes():
    """Names the router in front of Caddy hands straight to an x-ui inbound,
    with what that inbound is - shown even when no Caddy site exists."""
    routed = sni_routes()
    if not routed:
        return []
    ibs = {}
    try:
        import sqlite3
        con = sqlite3.connect(f"file:{XUI_DB}?mode=ro", uri=True, timeout=3)
        for i, remark, port, ss in con.execute("select id, remark, port, stream_settings from inbounds"):
            try:
                st = json.loads(ss or "{}")
            except ValueError:
                st = {}
            rs = st.get("realitySettings") or {}
            ibs[int(port or 0)] = {"id": i, "remark": remark or "", "sec": st.get("security") or "",
                                   "real": str(rs.get("target") or rs.get("dest") or "")}
        con.close()
    except Exception:
        pass
    out = []
    for name, t in sorted(routed.items()):
        ib = ibs.get(int(t.rsplit(":", 1)[1]), {})
        out.append({"name": name, "target": t, "id": ib.get("id"), "remark": ib.get("remark", ""),
                    "kind": ib.get("sec", ""), "real": ib.get("real", "")})
    return out


def xui_inbound_ports():
    """port -> what the x-ui inbound on that port speaks (security, transport,
    path), so a site route can be checked against it. Empty without x-ui."""
    out = {}
    if not os.path.isfile(XUI_DB):
        return out
    try:
        import sqlite3
        con = sqlite3.connect(f"file:{XUI_DB}?mode=ro", uri=True, timeout=3)
        rows = con.execute("select id, remark, port, stream_settings from inbounds").fetchall()
        con.close()
    except Exception:
        return out
    for i, remark, port, ss in rows:
        try:
            st = json.loads(ss or "{}")
        except ValueError:
            st = {}
        net = str(st.get("network") or "tcp")
        conf = st.get(net + "Settings") or st.get({"splithttp": "xhttpSettings"}.get(net, ""), {}) or {}
        path = str(conf.get("path") or conf.get("serviceName") or "") if isinstance(conf, dict) else ""
        out[int(port or 0)] = {"id": i, "remark": remark or "", "sec": str(st.get("security") or "none"),
                               "net": net, "path": path}
    return out


def route_problems(target, path, insecure, ib):
    """Why Caddy -> x-ui inbound cannot work for this route, as message keys.
    Plain HTTP to a TLS inbound answers 400 ('HTTP request to an HTTPS
    server'); TLS to a plain inbound fails the handshake (502)."""
    if not ib:
        return []
    https = target.startswith("https://")
    h2c = target.startswith("h2c://")
    warn = []
    if ib["sec"] == "reality":
        return ["rw_reality"]
    if ib["sec"] == "tls" and not https:
        warn.append("rw_tls_plain")
    elif https and ib["sec"] != "tls":
        warn.append("rw_plain_https")
    elif https and not insecure:
        warn.append("rw_verify")
    grpc_like = ib["net"] in ("xhttp", "splithttp", "grpc")
    if grpc_like and not h2c and ib["sec"] != "tls":
        warn.append("rw_need_h2c")
    elif h2c and ib["net"] in ("ws", "httpupgrade"):
        warn.append("rw_no_h2c")
    ip = ib["path"].split("?")[0]
    rp = (path or "").rstrip("*").rstrip("/")
    if ip and rp and ib["net"] != "grpc" and not ip.startswith(rp):
        warn.append("rw_path")
    return warn


def check_routes(info, ibs):
    """Adds to each route the x-ui inbound its backend port belongs to and
    what does not fit between them (see route_problems)."""
    for r in info["routes"]:
        t = r["target"]
        m = re.fullmatch(r"(?:(?:https?|h2c)://)?(?:127\.0\.0\.1|localhost|\[::1\])?:?(\d{1,5})/?", t)
        ib = ibs.get(int(m.group(1))) if m else None
        if not ib:
            continue
        r["inbound"] = {"id": ib["id"], "remark": ib["remark"], "sec": ib["sec"],
                        "net": ib["net"], "path": ib["path"]}
        if not r.get("disabled"):
            r["warn"] = route_problems(t, r["path"], info["insecure"], ib)


def site_file_path(domain):
    active = os.path.join(SITES_DIR, domain + ".caddy")
    if os.path.isfile(active):
        return active, False
    off = os.path.join(SITES_DIR, domain + ".caddy.disabled")
    if os.path.isfile(off):
        return off, True
    return "", False


def reload_caddy_safe():
    env = os.environ.copy()
    try:
        with open("/etc/smart-caddy-cloudflare.env") as fh:
            for line in fh:
                m = re.match(r"^\s*CF_API_TOKEN\s*=\s*(.+?)\s*$", line)
                if m:
                    env["CF_API_TOKEN"] = m.group(1).strip().strip('"').strip("'")
    except OSError:
        pass
    v = subprocess.run(["caddy", "validate", "--config", "/etc/caddy/Caddyfile"],
                       capture_output=True, text=True, timeout=20, env=env)
    if v.returncode != 0:
        return False, (v.stderr or v.stdout or "caddy validate failed").strip()[-800:]
    r = subprocess.run(["systemctl", "reload", "caddy"], capture_output=True, text=True, timeout=20)
    if r.returncode != 0:
        return False, (r.stderr or r.stdout or "caddy reload failed").strip()[-800:]
    return True, ""


def toggle_route_in_text(text, rpath, enabled):
    lines = text.splitlines(keepends=True)
    meta_pat = re.compile(
        r"^([ \t]*# route: )" + re.escape(rpath)
        + r"(?: \((ws|web|h2c)(?:,(open|inb))?(?:,(off))?\))?(?:[ \t]*\|[ \t]*(.*?))?[ \t]*(\r?\n?)$"
    )
    h_pat = re.compile(r"^([ \t]*)handle[ \t]+" + re.escape(rpath) + r"[ \t]*\{\s*$")
    off_h_pat = re.compile(r"^([ \t]*)# off:[ \t]*handle[ \t]+" + re.escape(rpath) + r"[ \t]*\{\s*$")

    meta_idx = None
    for i, ln in enumerate(lines):
        if meta_pat.match(ln):
            meta_idx = i
            break

    if not enabled:
        h_idx = None
        start = meta_idx + 1 if meta_idx is not None else 0
        for i in range(start, len(lines)):
            if h_pat.match(lines[i]):
                h_idx = i
                break
            if meta_idx is not None and lines[i].strip() and not lines[i].strip().startswith("#"):
                break
        if h_idx is None:
            if any(off_h_pat.match(ln) for ln in lines):
                return text, True
            return text, False
        depth = 0
        end_idx = h_idx
        for i in range(h_idx, len(lines)):
            s = lines[i].strip()
            if s and not s.startswith("#"):
                if s == "}":
                    depth -= 1
                elif s.split()[-1] == "{":
                    depth += 1
            end_idx = i
            if depth <= 0:
                break
        indent = h_pat.match(lines[h_idx]).group(1)
        for i in range(h_idx, end_idx + 1):
            ln = lines[i]
            body = ln[len(indent):] if ln.startswith(indent) else ln
            lines[i] = indent + "# off: " + body
        if meta_idx is not None:
            m = meta_pat.match(lines[meta_idx])
            kd = m.group(2) or "web"
            rl = m.group(3) or "open"
            lb = (m.group(5) or "").strip()
            nl = m.group(6) or "\n"
            lines[meta_idx] = f"{m.group(1)}{rpath} ({kd},{rl},off)" + (f" | {lb}" if lb else "") + nl
        else:
            lines.insert(h_idx, f"{indent}# route: {rpath} (web,open,off)\n")
        return "".join(lines), True

    # Enable: uncomment # off: lines and drop ,off from # route: metadata.
    oh_idx = None
    start = meta_idx + 1 if meta_idx is not None else 0
    for i in range(start, len(lines)):
        if off_h_pat.match(lines[i]):
            oh_idx = i
            break
    if oh_idx is None:
        if any(h_pat.match(ln) for ln in lines):
            return text, True
        return text, False
    i = oh_idx
    while i < len(lines):
        m_off = re.match(r"^([ \t]*)# off: ?(.*)$", lines[i], re.S)
        if not m_off:
            break
        lines[i] = m_off.group(1) + m_off.group(2)
        i += 1
    if meta_idx is not None:
        m = meta_pat.match(lines[meta_idx])
        kd = m.group(2) or "web"
        rl = m.group(3) or "open"
        lb = (m.group(5) or "").strip()
        nl = m.group(6) or "\n"
        lines[meta_idx] = f"{m.group(1)}{rpath} ({kd},{rl})" + (f" | {lb}" if lb else "") + nl
    return "".join(lines), True


def read_sites():
    sites = []
    try:
        raw_names = sorted(os.listdir(SITES_DIR))
    except OSError:
        return sites
    entries = []
    seen = set()
    for n in raw_names:
        if n.endswith(".caddy"):
            d = n[:-6]
            seen.add(d)
            entries.append((d, n, False))
    for n in raw_names:
        if n.endswith(".caddy.disabled"):
            d = n[:-15]
            if d not in seen:
                entries.append((d, n, True))
    entries.sort(key=lambda x: x[0])
    routed = sni_routes()
    ibs = xui_inbound_ports()

    for domain, name, is_disabled in entries:
        try:
            with open(os.path.join(SITES_DIR, name)) as fh:
                text = fh.read()
        except OSError:
            continue

        info = parse_site(text)
        if info["host_header"] == domain:      # same as {host}: nothing forced
            info["host_header"] = ""
        check_routes(info, ibs)

        cert, expires, cert_file, key_file = "auto", None, "", ""
        m = re.search(r"^\s*tls\s+(/\S+)\s+(/\S+)", text, re.M)
        if "tls internal" in text:
            cert = "internal"
        elif info["behind_xray"]:
            cert = "xray"
        elif info["no_tls"]:
            cert = "none"
        elif m:
            cert = "certbot"
            cert_file, key_file = m.group(1), m.group(2)
            expires = cert_expiry(cert_file)
        else:
            cert_file = caddy_cert_file(domain)
            if cert_file:
                cert = "caddy"
                key_file = cert_file[:-4] + ".key"
                expires = cert_expiry(cert_file)
            else:
                cert = "pending"

        info.update({
            "domain": domain,
            "disabled": is_disabled,
            "cert": cert,
            "expires": expires,
            "cert_file": cert_file,
            "key_file": key_file,
            "cert_via": "cloudflare" if re.search(r"^\s*dns\s+cloudflare", text, re.M) else "",
            "imported": bool(re.search(r"^# (imported by|custom config)", text, re.M)),
            "name": (re.search(r"^# name: (.+)$", text, re.M) or [None, ""])[1].strip(),
            # :443 for this name goes past Caddy to Xray (127.0.0.1:port)
            "sni": "" if info["behind_xray"] else routed.get(domain, ""),
        })
        sites.append(info)
    return sites


def read_log(limit=150):
    try:
        with open(ACTIVITY_LOG) as fh:
            lines = fh.read().splitlines()[-limit:]
    except OSError:
        return []
    out = []
    for line in reversed(lines):
        try:
            out.append(json.loads(line))
        except ValueError:
            pass
    return out


def port_owner(port):
    """Which process holds this TCP port, if any. Empty when it is free."""
    try:
        out = subprocess.run(["ss", "-tnlpH"], capture_output=True, text=True, timeout=5)
    except Exception:
        return ""
    suffix = ":" + str(port)
    mine = front_ip()
    for line in out.stdout.splitlines():
        cols = line.split()
        if len(cols) < 4 or not cols[3].endswith(suffix):
            continue
        # On a multi-address box Caddy binds one IP; a service on another
        # address is no conflict and must not trigger the Xray hint.
        host = cols[3][:-len(suffix)].split("%")[0]
        if mine and host not in (mine, "0.0.0.0", "*", "[::]"):
            continue
        m = re.search(r'users:\(\("([^"]+)"', line)
        return m.group(1) if m else "?"
    return ""


def caddyfile_blocks():
    """Site blocks still living in the Caddyfile itself, via 'import --json'."""
    try:
        p = subprocess.run([CLI, "import", "--json"], capture_output=True,
                           text=True, timeout=20)
        return [b for b in json.loads(p.stdout or "[]") if b.get("kind") == "site"]
    except Exception:
        return []


def site_config(domain):
    fpath, _ = site_file_path(domain)
    if not fpath:
        return None
    try:
        with open(fpath) as fh:
            return fh.read()
    except OSError:
        return None


def front_proxy():
    """Caddy's https_port when something else owns :443 and hands traffic
    over (an SNI proxy such as DNSGuard). Mirrors caddy_front_port()."""
    try:
        with open("/etc/caddy/Caddyfile") as fh:
            lines = fh.read().splitlines()
    except OSError:
        return None
    if not lines or lines[0].strip() != "{":
        return None
    for line in lines[1:]:
        if line.startswith("}"):
            break
        m = re.match(r"\s*https_port\s+(\d+)", line)
        if m and m.group(1) != "443":
            name = "DNSGuard" if os.path.exists("/opt/dnsguard/.env") else port_owner(443)
            return {"port": m.group(1), "name": name or "?"}
    return None


# Server identity: a name, an icon and an accent colour, so two panels open
# side by side are told apart at a glance (tab title, favicon, header, login).
# Kept in its own file, which installs and updates never touch.
BRAND_FILE = os.environ.get("SMART_CADDY_BRAND", "/etc/smart-caddy-brand.json")
BRAND_COLORS = ("violet", "blue", "green", "orange", "pink", "red")


def clean_brand(d):
    d = d if isinstance(d, dict) else {}
    name = re.sub(r"[\x00-\x1f\x7f<>]", "", str(d.get("name", ""))).strip()[:32]
    icon = re.sub(r"[\x00-\x1f\x7f<>\s]", "", str(d.get("icon", "")))[:16]
    color = str(d.get("color", ""))
    return {"name": name, "icon": icon, "color": color if color in BRAND_COLORS else "violet"}


SITE_ORDER_FILE = "/etc/smart-caddy-site-order.json"

def load_site_order():
    try:
        with open(SITE_ORDER_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
            if isinstance(data, list):
                return [str(x).strip().lower() for x in data if isinstance(x, str) and x.strip()]
    except Exception:
        pass
    return []

def save_site_order(order):
    clean = []
    seen = set()
    for x in (order or []):
        d = str(x).strip().lower()
        if d and d not in seen and RE_DOMAIN.match(d):
            seen.add(d)
            clean.append(d)
    tmp = SITE_ORDER_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(clean, f)
    os.replace(tmp, SITE_ORDER_FILE)
    return clean

def load_brand():
    try:
        with open(BRAND_FILE) as fh:
            return clean_brand(json.load(fh))
    except Exception:
        return clean_brand({})


def save_brand(d):
    b = clean_brand(d)
    tmp = BRAND_FILE + ".tmp"
    with open(tmp, "w") as fh:
        json.dump(b, fh, ensure_ascii=False)
    os.chmod(tmp, 0o644)
    os.replace(tmp, BRAND_FILE)
    return b


def branded(html):
    """Bake the identity into the page so title and favicon are right on first paint."""
    js = json.dumps(load_brand()).replace("</", "<\\/")
    return html.replace("/*__BRAND__*/null", js)


def caddy_running():
    try:
        return subprocess.run(["systemctl", "is-active", "--quiet", "caddy"],
                              timeout=5).returncode == 0
    except Exception:
        return False


def run_cli(args, timeout=120, actor=None):
    """Run the smart-caddy CLI. argv list only - never a shell string.
    actor is recorded in the activity log as who made the change."""
    env = dict(os.environ, SMART_CADDY_SOURCE="panel")
    if actor:
        env["SMART_CADDY_ACTOR"] = actor
    try:
        p = subprocess.run([CLI] + args, capture_output=True, text=True,
                           timeout=timeout, env=env)
        clean = re.compile(r"\x1b\[[0-9;]*m")
        return {
            "ok": p.returncode == 0,
            "code": p.returncode,
            "out": clean.sub("", p.stdout + p.stderr).strip(),
        }
    except subprocess.TimeoutExpired:
        return {"ok": False, "code": -1, "out": "timed out"}
    except Exception as exc:
        return {"ok": False, "code": -1, "out": str(exc)}



# =============================================================================
#  Authentication
#
#  The panel owns its login instead of leaning on Caddy's basic_auth, so people
#  get a real form rather than the browser's native credential box. Passwords
#  are stored as PBKDF2-HMAC-SHA256; sessions are HMAC-signed cookies, which
#  keeps you logged in across a service restart without any server-side state.
# =============================================================================

def load_auth():
    try:
        with open(AUTH_FILE) as fh:
            return json.load(fh)
    except Exception:
        return None


def hash_password(password, salt=None, rounds=PBKDF2_ROUNDS):
    salt = salt or secrets.token_bytes(16)
    dk = hashlib.pbkdf2_hmac("sha256", password.encode(), salt, rounds)
    return salt.hex(), dk.hex(), rounds


def init_auth(user, password, path=AUTH_FILE):
    """Write the credentials file. Called by 'smart-caddy panel'."""
    salt, digest, rounds = hash_password(password)
    data = {
        "user": user,
        "salt": salt,
        "hash": digest,
        "rounds": rounds,
        "secret": secrets.token_hex(32),
    }
    old = os.umask(0o077)                 # 0600 from the moment it exists
    try:
        with open(path, "w") as fh:
            json.dump(data, fh, indent=2)
    finally:
        os.umask(old)
    os.chmod(path, 0o600)
    return True


def check_password(user, password):
    auth = load_auth()
    if not auth:
        return False
    try:
        dk = hashlib.pbkdf2_hmac("sha256", password.encode(),
                                 bytes.fromhex(auth["salt"]), auth["rounds"])
    except Exception:
        return False
    # compare_digest on both fields so a wrong username costs the same as a
    # wrong password and cannot be distinguished by timing
    ok_user = hmac.compare_digest(str(user), str(auth.get("user", "")))
    ok_pass = hmac.compare_digest(dk.hex(), auth.get("hash", ""))
    return ok_user and ok_pass


def make_token():
    auth = load_auth()
    if not auth:
        return None
    exp = str(int(time.time()) + SESSION_HOURS * 3600)
    sig = hmac.new(auth["secret"].encode(), exp.encode(), hashlib.sha256).hexdigest()
    return f"{exp}.{sig}"


def valid_token(token):
    auth = load_auth()
    if not auth or not token or "." not in token:
        return False
    exp, _, sig = token.partition(".")
    expect = hmac.new(auth["secret"].encode(), exp.encode(), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(sig, expect):
        return False
    try:
        return int(exp) > time.time()
    except ValueError:
        return False


# Crude but effective: slow down guessing without needing any storage.
_fails = {}

def throttle_check(ip):
    n, until = _fails.get(ip, (0, 0))
    return max(0, int(until - time.time()))

def throttle_fail(ip):
    n, _ = _fails.get(ip, (0, 0))
    n += 1
    delay = 0 if n < 5 else min(300, 2 ** (n - 4))
    _fails[ip] = (n, time.time() + delay)

def throttle_reset(ip):
    _fails.pop(ip, None)


class Handler(BaseHTTPRequestHandler):
    server_version = "smart-caddy-ui/" + VERSION

    def log_message(self, fmt, *args):
        sys.stderr.write("%s - %s\n" % (self.address_string(), fmt % args))

    # -- helpers ------------------------------------------------------------
    def send_json(self, obj, code=200):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)

    def send_html(self, html):
        body = html.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)

    def route_path(self):
        """The request path below BASE, or None when it lies outside it."""
        path = urlparse(self.path).path
        if BASE == "/":
            return path
        if path.startswith(BASE + "/"):
            return path[len(BASE):]
        return None

    def not_found(self):
        if urlparse(self.path).path == BASE:
            # the page loads api/... relative to itself, so it must end in "/"
            self.send_response(301)
            self.send_header("Location", BASE + "/")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        self.send_response(404)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def client_ip(self):
        return self.headers.get("X-Real-IP") or self.client_address[0]

    def is_https(self):
        return (self.headers.get("X-Forwarded-Proto", "").lower() == "https")

    def authed(self):
        raw = self.headers.get("Cookie", "")
        if not raw:
            return False
        try:
            return valid_token(SimpleCookie(raw).get(COOKIE).value)
        except Exception:
            return False

    def set_session(self, token, clear=False):
        bits = [f"{COOKIE}={'' if clear else token}",
                "Path=" + BASE.rstrip("/") + "/", "HttpOnly",
                "SameSite=Strict"]
        bits.append("Max-Age=0" if clear else f"Max-Age={SESSION_HOURS * 3600}")
        if self.is_https():
            bits.append("Secure")
        self.send_header("Set-Cookie", "; ".join(bits))

    def same_origin(self):
        """Reject cross-site POSTs. SameSite=Strict already blocks the cookie,
        this is the belt to that pair of braces."""
        origin = self.headers.get("Origin")
        if not origin:
            return True                      # curl and friends send none
        host = self.headers.get("X-Forwarded-Host") or self.headers.get("Host", "")
        return urlparse(origin).netloc == host

    def read_json(self):
        try:
            n = int(self.headers.get("Content-Length", "0"))
            if n <= 0 or n > 262144:
                return {}
            return json.loads(self.rfile.read(n).decode())
        except Exception:
            return {}

    # -- routes -------------------------------------------------------------
    def do_GET(self):
        path = self.route_path()
        if path is None:
            return self.not_found()
        if path == "/":
            return self.send_html(branded(PAGE if self.authed() else LOGIN_PAGE))
        if not self.authed():
            return self.send_json({"error": "unauthorized"}, 401)
        if path == "/api/state":
            return self.send_json({
                "version": VERSION,
                "changes": CHANGES,
                "front_ip": front_ip(),
                "caddy_running": caddy_running(),
                "ports": {"80": port_owner(80), "443": port_owner(443)},
                "front": front_proxy(),
                "sites": read_sites(),
                "site_order": load_site_order(),
                "direct": direct_routes(),
                "caddyfile": caddyfile_blocks(),
                "brand": load_brand(),
                "cloudflare": cf_state(),
                "xui": os.path.isfile(XUI_DB),
                "xui_ports": {str(k): v for k, v in xui_inbound_ports().items() if k},
            })
        if path == "/api/reality":
            return self.send_json(reality_state())
        if path == "/api/update-check":
            return self.send_json(update_check())
        if path == "/api/xui":
            x = xui_settings()
            return self.send_json({"ok": bool(x), "xui": x})
        if path == "/api/config":
            domain = (parse_qs(urlparse(self.path).query).get("domain") or [""])[0].lower()
            if not RE_DOMAIN.match(domain):
                return self.send_json({"ok": False, "out": "invalid domain"}, 400)
            text = site_config(domain)
            if text is None:
                return self.send_json({"ok": False, "out": "no such site"}, 404)
            return self.send_json({"ok": True, "domain": domain, "config": text})
        if path == "/api/doctor":
            return self.send_json(run_cli(["doctor"]))
        if path == "/api/log":
            return self.send_json({"ok": True, "log": read_log()})
        self.send_json({"error": "not found"}, 404)

    def actor(self):
        auth = load_auth() or {}
        return f"{auth.get('user', 'panel')}@{self.client_ip()}"

    def cli(self, args, timeout=120):
        return run_cli(args, timeout=timeout, actor=self.actor())

    def cli_detached(self, args, extra_env=None):
        """Start the CLI and return at once - for anything that restarts Caddy,
        which this very request travels through. The outcome goes to the
        activity log. Returns an error text, or "" when started."""
        env = dict(os.environ, SMART_CADDY_SOURCE="panel", SMART_CADDY_ACTOR=self.actor())
        env.update(extra_env or {})
        try:
            proc = subprocess.Popen([CLI] + args, env=env,
                                    stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                    stderr=subprocess.DEVNULL, start_new_session=True)
            threading.Thread(target=proc.wait, daemon=True).start()
        except Exception as exc:
            return str(exc)
        return ""

    def do_add(self, data, replace=False):
        domain = str(data.get("domain", "")).strip().lower()
        target = str(data.get("target", "")).strip()
        extra = str(data.get("extra", "")).strip("\n")
        if not RE_DOMAIN.match(domain):
            return self.send_json({"ok": False, "out": "invalid domain"}, 400)
        if len(extra) > 30000:
            return self.send_json({"ok": False, "out": "extra lines are too long"}, 400)
        blocks = str(data.get("blocks", "")).strip("\n")
        if len(blocks) > 30000:
            return self.send_json({"ok": False, "out": "other blocks are too long"}, 400)
        aliases = [a for a in re.split(r"[\s,]+", str(data.get("aliases", "")).strip().lower()) if a and a != domain]
        for a in aliases:
            if not RE_DOMAIN.match(a):
                return self.send_json({"ok": False, "out": f"invalid name: {a}"}, 400)
        if not target and extra.strip():
            target = "none"         # the extra lines serve the site
        elif not (RE_PORT.match(target) or RE_HOSTPORT.match(target)
                or RE_URL.match(target) or RE_DIR.match(target)
                or RE_REDIR.match(target) or RE_RESPOND.match(target) or RE_DOMAIN.match(target)):
            return self.send_json(
                {"ok": False,
                 "out": "backend must be a port, host:port, https://host:port, "
                        "a directory path, another domain, redirect:<url> or respond:<code>"}, 400)

        # The browser re-sends a POST when the connection drops before the
        # answer arrives (a front proxy like DNSGuard restarting mid-request).
        # The first copy already added the site - say so instead of failing.
        if not replace:
            f = os.path.join(SITES_DIR, domain + ".caddy")
            try:
                fresh = time.time() - os.path.getmtime(f) < 300
                with open(f) as fh:
                    same = (parse_site(fh.read())["target"] or "none") == target
            except OSError:
                fresh = same = False
            if fresh and same:
                return self.send_json({"ok": True, "out":
                    f"[ ok ] {domain} was added a moment ago with this backend - nothing more to do"})

        args = ["add", domain, target, "--yes", "--no-dns-check"]
        if replace:
            args.append("--replace")
        name = re.sub(r"[\x00-\x1f\x7f]", "", str(data.get("name", ""))).strip()[:60]
        if name:
            args += ["--name", name]

        for r in (data.get("routes") or []):
            rp = str((r or {}).get("path", "")).strip()
            rt = str((r or {}).get("target", "")).strip()
            if not rp and not rt:
                continue
            if not rp.startswith("/"):
                rp = "/" + rp
            if not RE_ROUTE.match(rp):
                return self.send_json({"ok": False, "out": f"invalid route path: {rp}"}, 400)
            if not (RE_PORT.match(rt) or RE_HOSTPORT.match(rt) or RE_URL.match(rt)
                    or RE_DIR.match(rt) or RE_REDIR.match(rt) or RE_RESPOND.match(rt) or RE_DOMAIN.match(rt)):
                return self.send_json({"ok": False, "out": f"invalid route backend: {rt}"}, 400)
            kind = str((r or {}).get("kind", ""))
            kind = kind if kind in ("ws", "web", "h2c") else "web"
            op = (r or {}).get("openable")
            spec = f"{kind},{'open' if op else 'inb'}:" if isinstance(op, bool) else f"{kind}:"
            args += ["--route", f"{spec}{rp}={rt}"]
            rlbl = re.sub(r"[\x00-\x1f\x7f|]", "", str((r or {}).get("label", ""))).strip()[:40]
            if rlbl:
                args += ["--route-label", f"{rp}={rlbl}"]
            rrw = str((r or {}).get("rewrite", "")).strip()
            if rrw:
                if not rrw.startswith("/"):
                    rrw = "/" + rrw
                if not RE_PATH.match(rrw):
                    return self.send_json({"ok": False, "out": f"invalid rewrite path: {rrw}"}, 400)
                args += ["--route-rewrite", f"{rp}={rrw}"]

        for p in (data.get("paths") or []):
            p = str(p).strip()
            if not p:
                continue
            if not p.startswith("/"):
                p = "/" + p
            if not RE_PATH.match(p):
                return self.send_json({"ok": False, "out": f"invalid path: {p}"}, 400)
            args += ["--path", p]

        hh = str(data.get("host_header", "")).strip()
        if hh:
            if not RE_HOST_H.match(hh):
                return self.send_json({"ok": False, "out": "invalid host header"}, 400)
            args += ["--host-header", hh]

        if data.get("behind_xray"): args.append("--behind-xray")
        if data.get("panel"):       args.append("--panel")
        if data.get("insecure"):    args.append("--insecure")
        if data.get("nobuffer"):    args.append("--no-buffer")
        cert = str(data.get("cert", ""))
        if cert == "caddy":         args.append("--auto-cert")
        elif cert == "cloudflare":  args.append("--dns-cloudflare")
        elif cert == "certbot":     args.append("--certbot")
        elif cert == "internal":    args.append("--self-signed")
        if data.get("self_signed"): args.append("--self-signed")
        if data.get("no_tls"):      args.append("--no-tls")
        if data.get("no_encode"):   args.append("--no-encode")
        if data.get("path_open") is False: args.append("--no-open")
        plbl = re.sub(r"[\x00-\x1f\x7f|]", "", str(data.get("path_label", ""))).strip()[:40]
        if plbl:
            args += ["--open-name", plbl]
        for a in aliases:
            args += ["--alias", a]

        prev_off_routes = []
        prev_site_off = False
        if replace:
            prev_path, prev_site_off = site_file_path(domain)
            if prev_path:
                try:
                    prev_text = open(prev_path, encoding="utf-8").read()
                    prev_off_routes = [r["path"] for r in parse_site(prev_text)["routes"] if r.get("disabled")]
                except OSError:
                    pass

        tmps = []
        try:
            for flag, txt in (("--extra-file", extra), ("--blocks-file", blocks)):
                if txt.strip():
                    fd, tmp = tempfile.mkstemp(prefix="smart-caddy-extra.", suffix=".caddy")
                    tmps.append(tmp)
                    with os.fdopen(fd, "w") as fh:
                        fh.write(txt + "\n")
                    args += [flag, tmp]
            res = self.cli(args, timeout=240)
            if res.get("ok") and (prev_off_routes or prev_site_off):
                active = os.path.join(SITES_DIR, domain + ".caddy")
                if os.path.isfile(active):
                    changed = False
                    if prev_off_routes:
                        txt = open(active, encoding="utf-8").read()
                        for rp in prev_off_routes:
                            new_txt, found = toggle_route_in_text(txt, rp, False)
                            if found and new_txt != txt:
                                txt = new_txt
                                changed = True
                        if changed:
                            tmp = active + ".tog.tmp"
                            with open(tmp, "w", encoding="utf-8") as fh:
                                fh.write(txt)
                            os.replace(tmp, active)
                    if prev_site_off:
                        os.replace(active, os.path.join(SITES_DIR, domain + ".caddy.disabled"))
                        changed = True
                    if changed:
                        reload_caddy_safe()
            return self.send_json(res)
        finally:
            for tmp in tmps:
                os.unlink(tmp)

    def do_POST(self):
        path = self.route_path()
        if path is None:
            return self.not_found()
        data = self.read_json()

        if not self.same_origin():
            return self.send_json({"ok": False, "out": "cross-origin request"}, 403)

        if path == "/api/login":
            ip = self.client_ip()
            wait = throttle_check(ip)
            if wait:
                return self.send_json(
                    {"ok": False, "out": f"too many attempts - wait {wait}s"}, 429)
            if check_password(str(data.get("user", "")), str(data.get("password", ""))):
                throttle_reset(ip)
                token = make_token()
                body = json.dumps({"ok": True}).encode()
                self.send_response(200)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self.set_session(token)
                self.end_headers()
                return self.wfile.write(body)
            throttle_fail(ip)
            time.sleep(0.4)
            return self.send_json({"ok": False, "out": "wrong username or password"}, 401)

        if path == "/api/logout":
            body = json.dumps({"ok": True}).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.set_session("", clear=True)
            self.end_headers()
            return self.wfile.write(body)

        if not self.authed():
            return self.send_json({"ok": False, "out": "unauthorized"}, 401)

        if path == "/api/add":
            return self.do_add(data)

        if path == "/api/edit":
            # Replaced in place: the old file is the rollback, so a rejected
            # edit leaves the site exactly as it was and it never goes down.
            return self.do_add(data, replace=True)

        if path == "/api/route-role":
            domain = str(data.get("domain", "")).strip().lower()
            rpath = str(data.get("path", "")).strip()
            has_open = "openable" in data
            openable = bool(data.get("openable"))
            has_label = "label" in data
            rlabel = re.sub(r"[\x00-\x1f\x7f|]", "", str(data.get("label", ""))).strip()[:40]
            if not RE_DOMAIN.match(domain) or (rpath and not RE_ROUTE.match(rpath)):
                return self.send_json({"ok": False, "out": "invalid domain or path"}, 400)
            fpath, _ = site_file_path(domain)
            if not fpath:
                return self.send_json({"ok": False, "out": "site not found"}, 404)
            text = open(fpath, encoding="utf-8").read()
            if not rpath:
                # site-level openable flag & optional display name (domain + Path prefix)
                new_text = text
                if has_open:
                    new_text = re.sub(r"^[ \t]*# openable:[ \t]*0[ \t]*\r?\n", "", new_text, flags=re.M)
                    if not openable:
                        new_text, n = re.subn(r"^([^{#\n][^{\n]*\{\r?\n)", r"\1\t# openable: 0\n", new_text, count=1, flags=re.M)
                        if not n:
                            return self.send_json({"ok": False, "out": "site block not found"}, 404)
                if has_label:
                    new_text = re.sub(r"^[ \t]*# openable-name:[^\r\n]*\r?\n", "", new_text, flags=re.M)
                    if rlabel:
                        new_text, n = re.subn(r"^([^{#\n][^{\n]*\{\r?\n)", lambda m: f"{m.group(1)}\t# openable-name: {rlabel}\n", new_text, count=1, flags=re.M)
                        if not n:
                            return self.send_json({"ok": False, "out": "site block not found"}, 404)
            else:
                pat = re.compile(r"^([ \t]*# route: )" + re.escape(rpath) + r"(?: \((ws|web|h2c)(?:,(open|inb))?(?:,(off))?\))?(?:[ \t]*\|[ \t]*(.*?))?[ \t]*$", re.M)
                def _rep(m):
                    kd = m.group(2) or "web"
                    rl = ("open" if openable else "inb") if has_open else (m.group(3) or "open")
                    off = ",off" if m.group(4) else ""
                    lb = rlabel if has_label else (m.group(5) or "").strip()
                    return f"{m.group(1)}{rpath} ({kd},{rl}{off})" + (f" | {lb}" if lb else "")
                new_text, n = pat.subn(_rep, text, count=1)
                if not n:
                    rl = "open" if openable else "inb"
                    suf = f" | {rlabel}" if (has_label and rlabel) else ""
                    hpat = re.compile(r"^([ \t]*)(handle[ \t]+" + re.escape(rpath) + r"[ \t]*\{)", re.M)
                    new_text, n = hpat.subn(lambda m: f"{m.group(1)}# route: {rpath} (web,{rl}){suf}\n{m.group(1)}{m.group(2)}", text, count=1)
                if not n:
                    return self.send_json({"ok": False, "out": "route not found"}, 404)
            tmp = fpath + ".role.tmp"
            with open(tmp, "w", encoding="utf-8") as fh:
                fh.write(new_text)
            os.replace(tmp, fpath)
            return self.send_json({"ok": True})

        if path == "/api/site-order":
            order = data.get("order", [])
            if not isinstance(order, list):
                return self.send_json({"ok": False, "out": "order must be a list"}, 400)
            saved = save_site_order(order)
            return self.send_json({"ok": True, "order": saved})

        if path == "/api/site-toggle":
            domain = str(data.get("domain", "")).strip().lower()
            enabled = bool(data.get("enabled"))
            if not RE_DOMAIN.match(domain):
                return self.send_json({"ok": False, "out": "invalid domain"}, 400)
            req_host = (self.headers.get("Host") or "").split(":")[0].strip().lower()
            if not enabled and req_host and domain == req_host:
                return self.send_json({"ok": False, "out": "cannot disable the panel domain itself"}, 400)
            active = os.path.join(SITES_DIR, domain + ".caddy")
            off = os.path.join(SITES_DIR, domain + ".caddy.disabled")
            src, dst = (off, active) if enabled else (active, off)
            if not os.path.isfile(src):
                if os.path.isfile(dst):
                    return self.send_json({"ok": True, "disabled": not enabled})
                return self.send_json({"ok": False, "out": "site not found"}, 404)
            os.replace(src, dst)
            ok, err = reload_caddy_safe()
            if not ok:
                os.replace(dst, src)
                return self.send_json({"ok": False, "out": err}, 500)
            return self.send_json({"ok": True, "disabled": not enabled})

        if path == "/api/route-toggle":
            domain = str(data.get("domain", "")).strip().lower()
            rpath = str(data.get("path", "")).strip()
            enabled = bool(data.get("enabled"))
            if not RE_DOMAIN.match(domain) or not rpath or not RE_ROUTE.match(rpath):
                return self.send_json({"ok": False, "out": "invalid domain or path"}, 400)
            fpath, site_off = site_file_path(domain)
            if not fpath:
                return self.send_json({"ok": False, "out": "site not found"}, 404)
            old_text = open(fpath, encoding="utf-8").read()
            new_text, found = toggle_route_in_text(old_text, rpath, enabled)
            if not found:
                return self.send_json({"ok": False, "out": "route not found"}, 404)
            if new_text != old_text:
                tmp = fpath + ".tog.tmp"
                with open(tmp, "w", encoding="utf-8") as fh:
                    fh.write(new_text)
                os.replace(tmp, fpath)
                if not site_off:
                    ok, err = reload_caddy_safe()
                    if not ok:
                        with open(tmp, "w", encoding="utf-8") as fh:
                            fh.write(old_text)
                        os.replace(tmp, fpath)
                        return self.send_json({"ok": False, "out": err}, 500)
            return self.send_json({"ok": True, "disabled": not enabled})

        if path == "/api/del":
            domain = str(data.get("domain", "")).strip().lower()
            if not RE_DOMAIN.match(domain):
                return self.send_json({"ok": False, "out": "invalid domain"}, 400)
            off = os.path.join(SITES_DIR, domain + ".caddy.disabled")
            if not os.path.isfile(os.path.join(SITES_DIR, domain + ".caddy")) and os.path.isfile(off):
                os.unlink(off)
                return self.send_json({"ok": True, "out": f"removed disabled site {domain}"})
            args = ["del", domain, "--yes",
                    "--purge-cert" if data.get("purge_cert") else "--keep-cert"]
            return self.send_json(self.cli(args))

        if path == "/api/import":
            doms = [str(d).strip().lower() for d in (data.get("domains") or [])]
            if not doms or not all(RE_DOMAIN.match(d) for d in doms):
                return self.send_json({"ok": False, "out": "invalid domain list"}, 400)
            if data.get("replace"):
                # overwrites a managed site, so only ever one, named explicitly
                if len(doms) != 1:
                    return self.send_json({"ok": False, "out": "replace takes one domain"}, 400)
                return self.send_json(self.cli(["import", doms[0], "--replace", "--yes"]))
            return self.send_json(self.cli(["import"] + doms + ["--yes"]))

        if path == "/api/put":
            domain = str(data.get("domain", "")).strip().lower()
            text = str(data.get("config", ""))
            if not RE_DOMAIN.match(domain):
                return self.send_json({"ok": False, "out": "invalid domain"}, 400)
            if not text.strip() or len(text) > 60000:
                return self.send_json({"ok": False, "out": "config is empty or too large"}, 400)
            fd, tmp = tempfile.mkstemp(prefix="smart-caddy-put.", suffix=".caddy")
            try:
                with os.fdopen(fd, "w") as fh:
                    fh.write(text if text.endswith("\n") else text + "\n")
                return self.send_json(self.cli(["put", domain, tmp]))
            finally:
                os.unlink(tmp)

        if path == "/api/sni":
            action = str(data.get("action", ""))
            if action not in ("enable", "disable"):
                return self.send_json({"ok": False, "out": "unknown action"}, 400)
            err = start_update(self.actor(), ("sni", action, "--yes"))
            if err:
                return self.send_json({"ok": False, "out": err})
            return self.send_json({"ok": True, "started": True})

        if path == "/api/reality":
            action = str(data.get("action", ""))
            if action == "sync":
                return self.send_json(self.cli(["reality", "sync"], timeout=120))
            if action == "off443" and str(data.get("id", "")).isdigit():
                return self.send_json(self.cli(["reality", "off443", str(data["id"])], timeout=180))
            if action == "on443" and str(data.get("id", "")).isdigit():
                dom = str(data.get("name", "")).strip().lower()
                if dom and not RE_DOMAIN.match(dom):
                    return self.send_json({"ok": False, "out": "invalid domain"}, 400)
                return self.send_json(self.cli(["reality", "on443", str(data["id"])] + ([dom] if dom else []), timeout=180))
            return self.send_json({"ok": False, "out": "unknown action"}, 400)

        if path == "/api/update":
            err = start_update(self.actor())
            if err:
                return self.send_json({"ok": False, "out": err})
            return self.send_json({"ok": True, "started": True,
                                   "out": "updating - the panel restarts in a moment; the result is in the activity log"})

        if path == "/api/renew":
            # Restarts Caddy - and this very request travels through Caddy -
            # so run it detached; the outcome lands in the activity log.
            domain = str(data.get("domain", "")).strip().lower()
            if not RE_DOMAIN.match(domain):
                return self.send_json({"ok": False, "out": "invalid domain"}, 400)
            err = self.cli_detached(["renew", domain])
            if err:
                return self.send_json({"ok": False, "out": err})
            return self.send_json({"ok": True, "started": True,
                                   "out": f"renewing {domain} - the result appears in the activity log"})

        if path == "/api/cloudflare":
            action = str(data.get("action", ""))
            if action == "token":
                token = re.sub(r"\s+", "", str(data.get("token", "")))
                if not re.fullmatch(r"[A-Za-z0-9._-]{20,200}", token):
                    return self.send_json({"ok": False, "out": "that does not look like a Cloudflare API token"})
                ok, zones = cf_check_token(token)
                if not ok:
                    return self.send_json({"ok": False, "out": zones})
                # saving restarts Caddy, which carries this request - run detached
                err = self.cli_detached(["cloudflare", "token", "-"], {"SMART_CADDY_CF_TOKEN": token})
                if err:
                    return self.send_json({"ok": False, "out": err})
                CF_CACHE["t"] = 0
                return self.send_json({"ok": True, "zones": zones})
            if action == "module":
                err = self.cli_detached(["cloudflare", "module"])
                if err:
                    return self.send_json({"ok": False, "out": err})
                CF_CACHE["t"] = 0
                return self.send_json({"ok": True, "started": True})
            if action == "clear":
                CF_CACHE["t"] = 0
                return self.send_json(self.cli(["cloudflare", "clear"]))
            return self.send_json({"ok": False, "out": "unknown action"}, 400)

        if path == "/api/cert":
            domain = str(data.get("domain", "")).strip().lower()
            if not RE_DOMAIN.match(domain):
                return self.send_json({"ok": False, "out": "invalid domain"}, 400)
            to = str(data.get("to", "caddy"))
            if to not in ("caddy", "cloudflare", "http"):
                return self.send_json({"ok": False, "out": "invalid method"}, 400)
            return self.send_json(self.cli(["cert", domain, to], timeout=180))

        if path == "/api/brand":
            try:
                return self.send_json({"ok": True, "brand": save_brand(data)})
            except Exception as exc:
                return self.send_json({"ok": False, "out": f"could not save: {exc}"}, 500)

        if path == "/api/fixbind":
            return self.send_json(self.cli(["fixbind"]))
        if path == "/api/repair":
            return self.send_json(self.cli(["repair"]))

        self.send_json({"error": "not found"}, 404)


LOGIN_PAGE = r"""<!doctype html>
<html lang="en" dir="ltr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Smart Caddy</title>
<link rel="icon" id="fav" href="data:,">
<meta name="color-scheme" content="dark light">
<script>(function(){var m=window.matchMedia('(prefers-color-scheme: light)'),k='sc-theme',d=document.documentElement;
function pick(){var v='auto';try{v=localStorage.getItem(k)||'auto';}catch(_){}d.setAttribute('data-theme',v==='auto'?(m.matches?'light':'dark'):v);d.setAttribute('data-pick',v);}
pick();if(m.addEventListener)m.addEventListener('change',pick);
window.scTheme=function(){var o=['auto','dark','light'],n=o[(o.indexOf(d.getAttribute('data-pick')||'auto')+1)%3];try{localStorage.setItem(k,n);}catch(_){}pick();return n;};})();</script>

<link href="https://fonts.googleapis.com/css2?family=IBM+Plex+Sans:wght@400;500;600&family=JetBrains+Mono:wght@400;500&family=Vazirmatn:wght@400;500;600;700&display=swap" rel="stylesheet">
<style>
@font-face{font-family:"Flags";font-display:swap;unicode-range:U+1F1E6-1F1FF,U+1F3F4,U+E0062-E007F;
  src:url("https://cdn.jsdelivr.net/npm/country-flag-emoji-polyfill@0.1.8/dist/TwemojiCountryFlags.woff2") format("woff2")}
:root{
  --bg:#16181d; --card:#1d2026; --ink:#eceef2; --mut:#a3a8b3; --line:rgba(226,230,238,.1);
  --acc:#8f80ff; --acc-2:#52c3ff; --acc-ink:#0b0c10; --bad:#ff7d8c; --sunk:rgba(0,0,0,.3); --hl:rgba(255,255,255,.08); color-scheme:dark;
}
html[data-theme=light]{--bg:#f4f5f7; --card:#fff; --ink:#15181e; --mut:#4f5664; --line:rgba(20,24,33,.12); --bad:#cf3f4d; --sunk:#f1f2f5; --hl:rgba(20,24,33,.06); color-scheme:light}
*{box-sizing:border-box}
html{background:var(--bg)}
body{background:transparent}
body{margin:0;min-height:100vh;display:grid;place-items:center;padding:24px 16px;color:var(--ink);overflow:hidden;
  font:15px/1.6 Flags,"IBM Plex Sans",ui-sans-serif,system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}
html[lang=fa] body{font-family:Flags,Vazirmatn,"IBM Plex Sans","Segoe UI",Tahoma,sans-serif}
.bg{position:fixed;inset:0;z-index:-1;pointer-events:none;background:var(--bg)}
.bg i{display:none}
.card{background:var(--card);border:1px solid var(--line);border-radius:18px;padding:32px 28px;width:100%;max-width:400px}
.mark{display:flex;align-items:center;gap:12px;margin-bottom:26px}
.logo{width:42px;height:42px;border-radius:10px;flex:none;display:grid;place-items:center;background:var(--acc);color:var(--acc-ink)}
.mark .grow{flex:1;min-width:0}
h1{font-size:19px;margin:0;font-weight:600}
.host{font-size:12.5px;color:var(--mut);margin-top:1px;direction:ltr;text-align:start;overflow-wrap:anywhere}
label{display:block;font-size:13px;font-weight:500;margin:0 0 7px}
input{width:100%;padding:12px 14px;border:1px solid var(--line);border-radius:12px;
  background:var(--sunk);color:var(--ink);font:inherit;font-size:14.5px;margin-bottom:16px}
input:focus{outline:none;border-color:var(--acc);box-shadow:0 0 0 3px color-mix(in srgb,var(--acc) 22%,transparent)}
button{width:100%;font:inherit;font-size:15px;font-weight:600;padding:12px;border-radius:12px;border:0;
  background:var(--acc);color:var(--acc-ink);cursor:pointer}
button:hover{filter:brightness(1.08)}
button:disabled{opacity:.55;cursor:default}
.lang{display:inline-flex;padding:3px;border-radius:99px;background:var(--hl);border:1px solid var(--line)}
.lang button{width:auto;border-radius:99px;background:transparent;color:var(--mut);box-shadow:none;
  font-size:12px;font-weight:500;padding:4px 10px}
.lang button.on{background:var(--ink);color:var(--bg);font-weight:600}
.srv{display:flex;align-items:center;justify-content:center;gap:9px;padding:10px 14px;margin:-8px 0 22px;border-radius:14px;
  font-weight:600;font-size:15px;background:color-mix(in srgb,var(--acc) 12%,transparent);
  border:1px solid color-mix(in srgb,var(--acc) 40%,transparent);overflow-wrap:anywhere}
.srv .ic{font-size:19px;line-height:1}
.err{font-size:13px;color:var(--bad);margin:0 0 14px;min-height:1.2em}
.foot{font-size:12px;color:var(--mut);margin:20px 0 0;text-align:center}
</style>
</head>
<body>
<div class="bg"><i></i><i></i><i></i></div>
<form class="card" id="f" autocomplete="on">
  <div class="mark">
    <div class="logo" aria-hidden="true"><svg width="22" height="22" viewBox="0 0 24 24" fill="none">
      <rect x="3" y="4" width="18" height="6" rx="2" stroke="#fff" stroke-width="1.8"/>
      <rect x="3" y="14" width="18" height="6" rx="2" stroke="#fff" stroke-width="1.8"/>
      <circle cx="7" cy="7" r="1.2" fill="#fff"/><circle cx="7" cy="17" r="1.2" fill="#fff"/>
    </svg></div>
    <div class="grow">
      <h1>Smart Caddy</h1>
      <div class="host" id="host"></div>
    </div>
    <div class="lang"><button type="button" data-lang="fa">فا</button><button type="button" data-lang="en">EN</button></div>
  </div>

  <div class="srv" id="srv" hidden><span class="ic" id="srv-icon"></span><span id="srv-name"></span></div>

  <label for="u" data-t="user">Username</label>
  <input id="u" name="username" autocomplete="username" dir="ltr" autofocus required>

  <label for="p" data-t="pass">Password</label>
  <input id="p" name="password" type="password" autocomplete="current-password" dir="ltr" required>

  <p class="err" id="err"></p>
  <button type="submit" id="b" data-t="signin">Sign in</button>
  <p class="foot" data-t="foot">Reverse proxy management</p>
</form>

<script>
const $ = s => document.querySelector(s);

// ---------------------------------------------------------------- identity
const BRAND_COLORS = {violet:['#8f80ff','#52c3ff'], blue:['#4f8bff','#3ee0ff'], green:['#2fd68f','#3ec9ff'],
                      orange:['#ff8a3d','#ffc94d'], pink:['#ff5fa2','#a77bff'], red:['#ff5468','#ff9d5c']};
let BRAND = Object.assign({name:'', icon:'', color:'violet'}, /*__BRAND__*/null || {});

function escXml(s){ return String(s).replace(/[&<>"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c])); }
// Favicon text: a flag becomes its two letters (Windows has no flag emoji),
// any other icon is used as is, else the name's initials, else "SM".
function favText(b){
  const cps = [...(b.icon || '')];
  if (cps.length === 2 && cps.every(c => { const n = c.codePointAt(0); return n >= 0x1F1E6 && n <= 0x1F1FF; }))
    return cps.map(c => String.fromCharCode(c.codePointAt(0) - 0x1F1E6 + 65)).join('');
  if (cps.length) return b.icon;
  const w = (b.name || '').trim().split(/\s+/).filter(Boolean);
  if (w.length) return (w.length > 1 ? [...w[0]][0] + [...w[1]][0] : [...w[0]].slice(0, 2).join('')).toUpperCase();
  return 'SM';
}
function favUrl(b){
  const c = BRAND_COLORS[b.color] || BRAND_COLORS.violet, txt = favText(b);
  const fs = /^[A-Z0-9]{1,2}$/.test(txt) ? 28 : ([...txt].length > 2 ? 22 : 36);
  const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">'
    + '<stop offset="0" stop-color="' + c[0] + '"/><stop offset="1" stop-color="' + c[1] + '"/></linearGradient></defs>'
    + '<rect width="64" height="64" rx="16" fill="url(#g)"/><text x="32" y="34" text-anchor="middle" dominant-baseline="middle" '
    + 'font-family="Segoe UI,Arial,sans-serif" font-weight="700" font-size="' + fs + '" fill="#fff">' + escXml(txt) + '</text></svg>';
  return 'data:image/svg+xml,' + encodeURIComponent(svg);
}
function brandTitle(b){ return (b.name ? (b.icon ? b.icon + ' ' : '') + b.name + ' · ' : '') + 'Smart Caddy'; }
function applyBrand(b){
  const c = BRAND_COLORS[b.color] || BRAND_COLORS.violet;
  document.documentElement.style.setProperty('--acc', c[0]);
  document.documentElement.style.setProperty('--acc-2', c[1]);
  $('#fav').href = favUrl(b);
  document.title = brandTitle(b);
  $('#srv').hidden = !(b.name || b.icon);
  $('#srv-icon').textContent = b.icon || '';
  $('#srv-icon').hidden = !b.icon;
  $('#srv-name').textContent = b.name || '';
}
applyBrand(BRAND);
const I18N = {
  en: {user:'Username', pass:'Password', signin:'Sign in', signing:'Signing in…',
       foot:'Reverse proxy management', wrong:'Wrong username or password',
       unreach:'Could not reach the server', failed:'Sign in failed'},
  fa: {user:'نام کاربری', pass:'رمز عبور', signin:'ورود', signing:'در حال ورود…',
       foot:'مدیریت ریورس پروکسی', wrong:'نام کاربری یا رمز عبور اشتباه است',
       unreach:'ارتباط با سرور برقرار نشد', failed:'ورود ناموفق بود'}
};
let LANG = 'en';
try { LANG = localStorage.getItem('sc-lang') || ''; } catch(_) {}
if (!I18N[LANG]) LANG = (navigator.language || '').startsWith('fa') ? 'fa' : 'en';
const t = k => I18N[LANG][k] || I18N.en[k] || k;
function applyLang(){
  document.documentElement.lang = LANG;
  document.documentElement.dir = LANG === 'fa' ? 'rtl' : 'ltr';
  document.querySelectorAll('[data-t]').forEach(e => e.textContent = t(e.dataset.t));
  document.querySelectorAll('[data-lang]').forEach(b => b.classList.toggle('on', b.dataset.lang === LANG));
}
document.querySelectorAll('[data-lang]').forEach(b => b.onclick = () => {
  LANG = b.dataset.lang;
  try { localStorage.setItem('sc-lang', LANG); } catch(_) {}
  applyLang();
});
applyLang();

document.getElementById('host').textContent = location.host;
const f = document.getElementById('f'), b = document.getElementById('b'),
      err = document.getElementById('err');
f.onsubmit = async e => {
  e.preventDefault();
  err.textContent = '';
  b.disabled = true; b.textContent = t('signing');
  try{
    const r = await fetch('api/login', {
      method:'POST', headers:{'Content-Type':'application/json'},
      body: JSON.stringify({user: u.value, password: p.value})
    });
    const d = await r.json();
    if (d.ok) { location.reload(); return; }
    err.textContent = r.status === 401 ? t('wrong') : (d.out || t('failed'));
  } catch(_) {
    err.textContent = t('unreach');
  }
  b.disabled = false; b.textContent = t('signin');
  p.value = ''; p.focus();
};
</script>
</body>
</html>
"""

PAGE = r"""<!doctype html>
<html lang="en" dir="ltr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="dark light">
<script>(function(){var m=window.matchMedia('(prefers-color-scheme: light)'),k='sc-theme',d=document.documentElement;
function pick(){var v='auto';try{v=localStorage.getItem(k)||'auto';}catch(_){}d.setAttribute('data-theme',v==='auto'?(m.matches?'light':'dark'):v);d.setAttribute('data-pick',v);}
pick();if(m.addEventListener)m.addEventListener('change',pick);
window.scTheme=function(){var o=['auto','dark','light'],n=o[(o.indexOf(d.getAttribute('data-pick')||'auto')+1)%3];try{localStorage.setItem(k,n);}catch(_){}pick();return n;};})();</script>

<title>Smart Caddy</title>
<link rel="icon" id="fav" href="data:,">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=IBM+Plex+Sans:wght@400;500;600&family=JetBrains+Mono:wght@400;500&family=Vazirmatn:wght@400;500;600;700&display=swap" rel="stylesheet">
<style>
@font-face{font-family:"Flags";font-display:swap;unicode-range:U+1F1E6-1F1FF,U+1F3F4,U+E0062-E007F;
  src:url("https://cdn.jsdelivr.net/npm/country-flag-emoji-polyfill@0.1.8/dist/TwemojiCountryFlags.woff2") format("woff2")}
:root{
  --bg:#16181d; --glass:#1d2026; --glass-2:#24272e; --glass-3:#2d3139;
  --stroke:rgba(226,230,238,.09); --stroke-2:rgba(226,230,238,.17);
  --ink:#eceef2; --mut:#b0b5bf; --dim:#959aa6;
  --acc:#8f80ff; --acc-2:#52c3ff; --acc-ink:#0b0c10; --warm:#ff9d5c;
  --ok:#5fe3a1; --warn:#ffc24d; --bad:#ff7d8c; --add:#5fe3a1; --del:#ff9aa5;
  --r:16px; --r-sm:10px;
  --blur:none;
  --font:Flags,"IBM Plex Sans",ui-sans-serif,system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;
  --mono:"JetBrains Mono",ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;
  --sunk:rgba(0,0,0,.2); --hl:var(--hl);
  color-scheme:dark;
}
/* light theme: same roles, light values (picked with the theme button; 'auto' follows the system) */
html[data-theme=light]{
  --bg:#f4f5f7; --glass:#ffffff; --glass-2:#f0f1f4; --glass-3:#e6e8ed;
  --stroke:rgba(20,24,33,.10); --stroke-2:rgba(20,24,33,.18);
  --ink:#15181e; --mut:#464c58; --dim:#636976;
  --sunk:#f1f2f5; --hl:rgba(20,24,33,.06);
  --ok:#14945e; --warn:#a86b12; --bad:#cf3f4d; --add:#14945e; --del:#cf3f4d;
  color-scheme:light;
}
*{box-sizing:border-box}
html{background:var(--bg)}
body{background:transparent}
body{margin:0;color:var(--ink);font:15px/1.6 var(--font);min-height:100vh;overflow-x:hidden}
html[lang=fa] body{font-family:Flags,Vazirmatn,var(--font)}

/* ---- background: one quiet surface; depth comes from surface steps and hairlines ---- */
.bg{position:fixed;inset:0;z-index:-1;pointer-events:none;background:var(--bg)}
.bg i{display:none}

.glass{background:var(--glass);border:1px solid var(--stroke);border-radius:var(--r)}

.wrap{max-width:none;margin:0;padding:22px 74px 72px}
@media(max-width:1200px){.wrap{padding-inline:40px}}
.ltr{direction:ltr;unicode-bidi:isolate}
.sub{color:var(--mut);font-size:13px}

/* ---- header ---- */
header.bar{display:flex;align-items:center;gap:14px;flex-wrap:wrap;padding:14px 18px;margin-bottom:24px}
.brand{display:flex;align-items:center;gap:12px;min-width:0}
.logo{width:40px;height:40px;border-radius:10px;flex:none;display:grid;place-items:center;background:var(--acc);color:var(--acc-ink)}
.brand h1{font-size:17px;line-height:1.2;margin:0;font-weight:600}
.brand .sub{font-size:12px}
.grow{flex:1}
.pill{display:inline-flex;align-items:center;gap:7px;font-size:12.5px;padding:5px 11px;
  border-radius:99px;background:var(--glass-2);border:1px solid var(--stroke);color:var(--mut)}
.dot{width:8px;height:8px;border-radius:99px;background:var(--dim);flex:none}
.dot.up{background:var(--ok);box-shadow:0 0 0 3px rgba(95,227,161,.18)}
.dot.down{background:var(--bad);box-shadow:0 0 0 3px rgba(255,125,140,.18)}
.lang{display:inline-flex;padding:3px;border-radius:99px;background:var(--glass-2);border:1px solid var(--stroke)}
.lang button{border:0;background:transparent;color:var(--mut);font-size:12.5px;padding:4px 12px;border-radius:99px}
.lang button.on{background:var(--ink);color:var(--bg);font-weight:600}

.srv{display:inline-flex;align-items:center;gap:8px;padding:6px 14px 6px 10px;border-radius:99px;font-weight:600;font-size:14px;
  background:color-mix(in srgb,var(--acc) 12%,transparent);border:1px solid color-mix(in srgb,var(--acc) 40%,transparent);
  max-width:100%;overflow:hidden}
.srv .ic{font-size:17px;line-height:1}
.srv .nm{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.swatches{display:flex;gap:10px;flex-wrap:wrap}
.swatches button{width:38px;height:38px;padding:0;border-radius:12px;border:2px solid transparent}
.swatches button.on{border-color:var(--ink);box-shadow:0 0 0 3px var(--stroke-2)}
.emojis{display:flex;gap:6px;flex-wrap:wrap;margin-top:10px}
.emojis button{padding:5px 9px;font-size:17px;line-height:1.2;border-radius:10px}
.bprev{display:flex;align-items:center;gap:14px;flex-wrap:wrap;padding:16px;border-radius:var(--r-sm);
  background:var(--sunk);border:1px solid var(--stroke);margin-top:20px}
.bprev img{width:40px;height:40px;border-radius:10px}
.bprev .tt{font-size:13px;color:var(--mut);background:var(--hl);padding:6px 12px;border-radius:8px 8px 0 0;max-width:100%;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
#b-name{direction:inherit;text-align:start;unicode-bidi:plaintext}

/* ---- side menu: icon rail, opens with names on hover (auto-hide); the pin keeps it open.
   Phones: a drawer from the side, opened with the menu button in the header ---- */
:root{--rail:66px;--side:232px;--gap:14px}
nav.tabs{position:fixed;z-index:20;top:var(--gap);bottom:var(--gap);inset-inline-start:var(--gap);width:var(--rail);
  display:flex;flex-direction:column;gap:4px;padding:10px;margin:0;border-radius:18px;
  overflow-x:hidden;overflow-y:auto;scrollbar-width:none;background:var(--glass);border:1px solid var(--stroke);
  transition:width .2s ease,box-shadow .2s ease,transform .25s ease}
nav.tabs::-webkit-scrollbar{display:none}
nav.tabs button{position:relative;display:flex;align-items:center;gap:12px;flex:none;width:100%;border:1px solid transparent;
  background:transparent;color:var(--mut);padding:11px 13px;border-radius:12px;font-size:14px;font-weight:500;
  white-space:nowrap;text-align:start}
nav.tabs button:hover{color:var(--ink);background:var(--glass)}
nav.tabs button.on{color:var(--ink);background:var(--glass-3)}
nav.tabs button.on::before{content:"";position:absolute;inset-inline-start:0;top:10px;bottom:10px;width:3px;
  border-radius:0 3px 3px 0;background:var(--acc)}
html[dir=rtl] nav.tabs button.on::before{border-radius:3px 0 0 3px}
nav.tabs button[hidden]{display:none}
nav.tabs svg{width:18px;height:18px;flex:none;opacity:.9}
nav.tabs button > span:not(.badge){transition:opacity .15s;overflow:hidden;text-overflow:ellipsis}
nav.tabs .badge{margin-inline-start:auto}
nav.tabs .hr{flex:none;height:1px;margin:2px 6px 6px;background:var(--stroke)}
nav.tabs #btn-pin{align-self:flex-start;width:auto;padding:8px 13px}
#btn-pin svg{transition:transform .15s}
html:not(.pin) #btn-pin svg{transform:rotate(35deg)}
html.pin #btn-pin{color:var(--acc)}
/* closed: the content sits right next to the icon rail and the menu opens over
   it on hover; pinned: the content makes room for the open menu */
body{padding-inline-start:calc(var(--rail) + var(--gap));transition:padding-inline-start .18s}
html.pin body{padding-inline-start:calc(var(--side) + var(--gap))}
@media(min-width:901px){
  html.pin nav.tabs,html:not(.pin):not(.navshut) nav.tabs:hover,html:not(.pin) nav.tabs:focus-within{width:var(--side)}
  html:not(.pin):not(.navshut) nav.tabs:hover,html:not(.pin) nav.tabs:focus-within{box-shadow:0 0 50px -6px rgba(0,0,0,.75)}
  /* closed rail: icons only, the count sits on the icon. navshut = closed right after a click, until the mouse leaves */
  html:not(.pin) nav.tabs:not(:hover):not(:focus-within) button > span:not(.badge),
  html.navshut:not(.pin) nav.tabs:not(:focus-within) button > span:not(.badge){opacity:0}
  html:not(.pin) nav.tabs:not(:hover):not(:focus-within) .badge,
  html.navshut:not(.pin) nav.tabs:not(:focus-within) .badge{position:absolute;top:2px;inset-inline-end:2px;inset-inline-start:auto;
    font-size:10px;min-width:16px;padding:0 4px;line-height:16px;box-shadow:0 0 0 2px var(--glass)}
}
#btn-menu{display:none;padding:8px 10px;line-height:0}
#btn-menu svg{width:20px;height:20px}
.scrim{display:none}
.badge{font-size:11px;font-weight:500;min-width:20px;padding:1px 7px;border-radius:99px;text-align:center;
  background:var(--glass-3);color:var(--mut);font-variant-numeric:tabular-nums}
.badge.warn{background:rgba(255,194,77,.18);color:var(--warn)}
.badge.new{background:var(--acc);color:var(--acc-ink)}

.tab{display:none;animation:fade .25s ease}
.tab.on{display:block}
@keyframes fade{from{opacity:0;transform:translateY(6px)}to{opacity:1;transform:none}}
.tab-head{display:flex;align-items:flex-end;gap:16px;flex-wrap:wrap;margin:0 4px 18px}
.tab-head .txt{flex:1;min-width:min(100%,260px)}
.tab-head h2{font-size:26px;line-height:1.25;margin:0 0 6px;font-weight:600;letter-spacing:-.01em}
html[lang=fa] .tab-head h2{letter-spacing:0;line-height:1.5}
.tab-head p{margin:0;color:var(--mut);font-size:14.5px;max-width:820px}

.card{padding:22px;margin-top:16px;min-width:0}
.card:first-child{margin-top:0}
.card h3{font-size:14px;margin:0 0 14px;color:var(--mut);font-weight:500}
html[lang=fa] .card h3{letter-spacing:0}
.h2row{display:flex;align-items:center;gap:10px;margin-bottom:12px;flex-wrap:wrap}
.h2row h3{margin:0}

/* ---- tiles ---- */
.tiles{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,150px),1fr));gap:14px}
.tile{padding:18px 20px;position:relative;overflow:hidden}
.tile span{display:block;font-size:12.5px;color:var(--mut)}
.tile b{display:block;font-size:32px;line-height:1.15;margin-top:6px;font-weight:600;font-variant-numeric:tabular-nums}
.tile small{display:block;font-size:12.5px;color:var(--mut);margin-top:4px}
.tile.ok{--tc:var(--ok)}
.tile.warn{--tc:var(--warn)} .tile.warn b{color:var(--warn)}
.tile.blue{--tc:var(--acc-2)}

.ov{display:grid;grid-template-columns:minmax(0,1.3fr) minmax(0,1fr);gap:14px;margin-top:16px}
.ov .card{margin-top:0}
.ov-log{grid-column:1/-1}
.ovr{display:grid;grid-template-columns:minmax(0,1fr) minmax(80px,1.1fr) auto;gap:14px;align-items:center;padding:9px 0;border-top:1px solid var(--stroke);font-size:13.5px}
.ovr:first-child{border-top:0;padding-top:0}
.ovr .nm{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.ovr .v{color:var(--mut);font-variant-numeric:tabular-nums;white-space:nowrap;text-align:end}
.dbar{height:6px;border-radius:3px;background:var(--glass-3);overflow:hidden}
.dbar i{display:block;height:100%;border-radius:3px;background:var(--mut)}
.dbar i.warn{background:var(--warn)} .dbar i.bad{background:var(--bad)}
.svc{display:flex;align-items:center;gap:10px;padding:9px 0;border-top:1px solid var(--stroke);font-size:13.5px}
.svc:first-child{border-top:0;padding-top:0}
.svc .k{color:var(--mut);flex:1;min-width:0}
.svc .val{text-align:end;overflow-wrap:anywhere}
.lgr{display:grid;grid-template-columns:auto minmax(110px,auto) minmax(0,1fr) auto;gap:12px;align-items:center;padding:9px 0;border-top:1px solid var(--stroke);font-size:13.5px}
.lgr:first-child{border-top:0;padding-top:0}
.lgr .when{color:var(--dim);font-variant-numeric:tabular-nums;white-space:nowrap}
.lgr .what{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.lgr .what .ltr{color:var(--mut)}
.ov .empty{color:var(--dim);font-size:13.5px}
@media(max-width:900px){.ov{grid-template-columns:1fr}.lgr{grid-template-columns:auto minmax(0,1fr)}.lgr .when,.lgr .tag{display:none}}
.quick{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,240px),1fr));gap:14px;margin-top:16px}
.qa{display:flex;gap:14px;align-items:flex-start;padding:18px;text-align:start;cursor:pointer;
  font:inherit;color:inherit;width:100%;transition:background-color .15s,border-color .15s}
.qa:hover{background:var(--glass-2);border-color:var(--stroke-2)}
.qa .ic{width:38px;height:38px;border-radius:10px;flex:none;display:grid;place-items:center;background:var(--glass-3);color:var(--mut)}
.qa .ic svg{stroke:currentColor}
.qa .ic svg{width:19px;height:19px}
.qa b{display:block;font-size:15px;margin-bottom:3px}
.qa span{display:block;font-size:13px;color:var(--mut);line-height:1.5}

/* ---- sites ---- */
.slist{display:grid;gap:8px}
.site{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1.5fr) minmax(0,1.15fr) auto;
  gap:12px 24px;align-items:start;padding:16px 20px;border-radius:var(--r-sm)}
.shead{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1.5fr) minmax(0,1.15fr) auto;gap:24px;
  padding:0 21px 2px;font-size:12px;color:var(--dim)}
.shead span:last-child{min-width:150px}
.slist.withhead .site .lbl{display:none}
.site .ssl{display:inline-flex;align-items:center;gap:6px;flex-wrap:wrap;margin:0 0 5px;margin-inline-end:5px}
.site .ssl .tag{margin:0}
button.link.mini{padding:2px 9px;font-size:12px;border:1px solid var(--stroke-2);border-radius:99px;color:var(--mut)}
button.link.mini:hover{color:var(--ink);background:var(--glass-3)}
.acts button.edit{border:1px solid var(--stroke-2);color:var(--ink)}
.acts button.edit:hover{background:var(--glass-3)}
.site .lbl{display:block;font-size:11.5px;color:var(--dim);margin-bottom:4px}
.dom{font-weight:600;font-size:15px;overflow-wrap:anywhere}
.sname{font-size:12.5px;font-weight:500;color:var(--mut);margin-bottom:2px;overflow-wrap:anywhere}
.dom a{color:inherit;text-decoration:none;border-bottom:1px solid var(--stroke-2)}
.dom a:hover{border-color:var(--acc)}
.cf-state{display:flex;flex-wrap:wrap;gap:8px;margin:0 0 16px}
.cert-card .acts2{display:flex;flex-wrap:wrap;gap:6px 14px;align-items:center}
.note.info{border-color:rgba(82,195,255,.3);background:rgba(82,195,255,.06)}
.cert-card{padding:16px 18px;display:grid;gap:10px}
.cert-card .chead{display:flex;flex-wrap:wrap;align-items:center;gap:8px 12px}
.cert-card .sec-d{margin:0}
#add.sni-simple .full-only{display:none}
#add.direct-mode .full-only:not(.kindbox){display:none}
#add.direct-mode #sb-full{display:none}
.dhead{margin:26px 0 4px;font-size:16px}
#add.sni-simple #f-target{display:none}
.sbopts{display:grid;gap:8px;margin:6px 0 12px}
.sbopts label{display:flex;gap:8px;align-items:center;cursor:pointer;font-weight:600}
.sbopts input[type=text]{margin:0 0 6px 26px;width:calc(100% - 26px)}
html[dir=rtl] .sbopts input[type=text]{margin:0 26px 6px 0}
.sline{font-size:12.5px;color:var(--dim);margin-top:4px}
.cpath{display:grid;grid-template-columns:auto minmax(0,1fr) auto;gap:10px;align-items:center}
.cpath .lbl{font-size:11.5px;color:var(--dim);min-width:72px}
.cpath code{overflow-wrap:anywhere;word-break:break-all}
@media (max-width:620px){.cpath{grid-template-columns:minmax(0,1fr) auto}.cpath .lbl{grid-column:1/-1}}
.rt{font-size:12.5px;color:var(--mut);margin-top:6px;overflow-wrap:anywhere}
.acts{display:flex;gap:4px;flex-wrap:wrap;justify-content:flex-end}
code{font:12.5px/1.45 var(--mono);direction:ltr;unicode-bidi:isolate;
  background:var(--hl);padding:2px 6px;border-radius:6px;overflow-wrap:anywhere}
.tag{font-size:11.5px;padding:2px 9px;border-radius:99px;background:var(--glass-2);border:1px solid var(--stroke);
  color:var(--mut);margin:0 0 5px;margin-inline-end:5px;display:inline-block}
.tag.ok{color:var(--ok);border-color:rgba(95,227,161,.35);background:rgba(95,227,161,.08)}
.tag.warn{color:var(--warn);border-color:rgba(255,194,77,.35);background:rgba(255,194,77,.08)}
.tag.bad{color:var(--bad);border-color:rgba(255,125,140,.35);background:rgba(255,125,140,.08)}
.tag.cdn{color:var(--ink);border-color:var(--stroke-2);background:var(--glass-3)}

/* ---- form ---- */
.sec{border:0;margin:0;padding:22px;min-width:0}
.sec + .sec{margin-top:14px}
.sec legend{display:flex;align-items:center;gap:10px;float:left;width:100%;padding:0;margin:0 0 4px;font-size:16px;font-weight:600}
.sec legend + *{clear:both}
.num{width:26px;height:26px;border-radius:8px;display:grid;place-items:center;font-size:13px;font-weight:700;
  background:var(--acc);color:var(--acc-ink);flex:none}
.sec-d{color:var(--mut);font-size:13.5px;margin:0 0 18px}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,320px),1fr));gap:18px 22px}
.full{grid-column:1/-1}
label{display:block;font-size:13px;color:var(--ink);font-weight:500;margin-bottom:7px}
label .opt{color:var(--dim);font-weight:400}
input[type=text],input[type=password],select{width:100%;padding:11px 13px;border:1px solid var(--stroke);border-radius:var(--r-sm);
  background:var(--sunk);color:var(--ink);font:inherit;font-size:14px;transition:border-color .15s,background .15s}
input[type=text],input[type=password]{direction:ltr;text-align:left}
input[type=text]::placeholder,input[type=password]::placeholder{color:var(--dim)}
input[type=text]:focus,input[type=password]:focus,select:focus{outline:none;border-color:var(--acc);background:var(--sunk);
  box-shadow:0 0 0 3px color-mix(in srgb,var(--acc) 22%,transparent)}
input[readonly]{opacity:.65}
select{appearance:none;-webkit-appearance:none;padding-inline-end:36px;cursor:pointer;
  background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='12' height='8' fill='none'%3E%3Cpath d='M1 1.5 6 6.5l5-5' stroke='%23a9a6bd' stroke-width='1.6' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E");
  background-repeat:no-repeat;background-position:right 13px center}
html[dir=rtl] select{background-position:left 13px center}
select option{background:var(--glass);color:var(--ink)}
select{color-scheme:inherit}
select:disabled{opacity:.45;cursor:default}
.hint{font-size:12.5px;color:var(--mut);margin-top:8px;line-height:1.7}
.hint code{font-size:11.5px}
.route{display:grid;grid-template-columns:minmax(0,1fr) auto minmax(0,1fr) auto;
  gap:10px 8px;align-items:center;margin-bottom:12px;padding:12px;border-radius:var(--r-sm);
  border:1px solid var(--stroke);background:var(--sunk)}
.route .r-opts{grid-column:1/-1;display:flex;flex-wrap:wrap;align-items:center;gap:8px 14px}
.route .r-kind{margin:0}
.route .r-role{margin:0}
.route input[type=text].r-lbl{width:140px;flex:0 1 150px;padding:4px 9px;font-size:12px;line-height:1.4;border-radius:8px;direction:inherit;text-align:start}
.route .r-lbl[hidden]{display:none}
.route .r-help{grid-column:1/-1;margin:0}
.route .r-warn{grid-column:1/-1;font-size:12.5px;line-height:1.7}
.route .r-warn .sline{margin-top:0}
.route.bad{border-color:rgba(255,194,77,.55);background:rgba(255,194,77,.05)}
.rw-head{color:var(--warn);font-weight:600;margin-top:6px}
.rw-item{display:flex;flex-wrap:wrap;align-items:center;gap:6px 10px;margin-top:6px;color:var(--ink)}
.rw-item .tag{flex:none}
.rw-item .msg{flex:1 1 320px;min-width:0}
button.rw-fix{flex:none;padding:5px 12px;font-size:12.5px;border-color:rgba(255,194,77,.45);color:var(--warn)}
#rw-sum button.link{padding:2px 6px;color:var(--warn);font-family:var(--mono,ui-monospace,monospace)}
.pills{display:flex;flex-wrap:wrap;gap:8px}
.pills label{display:inline-flex;align-items:center;gap:8px;margin:0;cursor:pointer;padding:9px 14px;
  border-radius:10px;border:1px solid var(--stroke-2);background:var(--glass-2);font-size:14px;font-weight:500;
  color:var(--ink);transition:border-color .15s,background-color .15s,color .15s}
.pills label:hover{background:var(--glass-3)}
.pills label[hidden]{display:none}
.pills label:has(input:checked){border-color:var(--acc);color:var(--ink);
  background:color-mix(in srgb,var(--acc) 16%,var(--glass));box-shadow:inset 0 0 0 1px var(--acc)}
.pills input{margin:0;flex:none;accent-color:var(--acc);width:15px;height:15px}
.pills.sm label{padding:6px 11px;font-size:12.5px}
.kindbox .what,#sni-box .what{font-weight:600;font-size:15px;margin:0 0 12px}
.note.warn{border-color:rgba(255,194,77,.35);background:rgba(255,194,77,.08)}
.howto{margin-top:14px}
.howto summary{cursor:pointer;color:var(--acc);font-weight:600;font-size:13.5px}
.howto ol{margin:10px 0 0;padding-inline-start:22px;line-height:1.9;font-size:13.5px;color:var(--mut)}
.howto ol b{color:var(--ink)}
.howto li{margin-bottom:4px}
details.sec>summary{cursor:pointer;list-style:none;display:flex;align-items:center;gap:10px;font-weight:600}
details.sec>summary::-webkit-details-marker{display:none}
details.sec[open]>summary{margin-bottom:12px}
#f-extra,#f-blocks{min-height:120px;font-family:var(--mono,ui-monospace,monospace);font-size:13px}
.xtra-more{display:grid;gap:8px;margin-top:18px;padding-top:16px;border-top:1px solid var(--line,rgba(127,127,127,.2))}
.xtra-more .checks{margin:6px 0}
.route .arr{color:var(--dim)}
html[dir=rtl] .route .arr{transform:scaleX(-1)}
.routes-empty{font-size:13px;color:var(--dim);padding:4px 0 10px}
.note{font-size:13px;line-height:1.7;padding:12px 16px;border-radius:var(--r-sm);margin-bottom:14px;
  border:1px solid rgba(255,194,77,.35);background:rgba(255,194,77,.08)}
.checks{display:grid;gap:12px;grid-template-columns:repeat(auto-fit,minmax(min(100%,280px),1fr))}
.checks label{display:flex;align-items:flex-start;gap:16px;margin:0;cursor:pointer;padding:16px 18px;
  border-radius:12px;border:1px solid var(--stroke);background:var(--glass-2);transition:border-color .15s,background-color .15s}
.checks label:hover{border-color:var(--stroke-2)}
.checks label > span{flex:1;min-width:0}
.checks input[type=checkbox]{order:2;appearance:none;-webkit-appearance:none;position:relative;width:38px;height:22px;
  margin:1px 0 0;border-radius:11px;background:var(--glass-3);border:1px solid var(--stroke-2);cursor:pointer;
  transition:background-color .15s,border-color .15s}
.checks input[type=checkbox]::before{content:"";position:absolute;top:2px;inset-inline-start:2px;width:16px;height:16px;border-radius:50%;
  background:var(--mut);transition:transform .15s,background-color .15s}
.checks input[type=checkbox]:checked{background:var(--acc);border-color:var(--acc)}
.checks input[type=checkbox]:checked::before{background:#fff;transform:translateX(16px)}
html[dir=rtl] .checks input[type=checkbox]:checked::before{transform:translateX(-16px)}
.checks input[type=checkbox]:focus-visible{outline:2px solid var(--acc);outline-offset:2px}
.checks label:has(input:checked){border-color:color-mix(in srgb,var(--acc) 60%,transparent);background:color-mix(in srgb,var(--acc) 8%,var(--glass))}
.checks input{flex:none}
.checks b{display:block;font-weight:600;font-size:14px}
.checks .hint{margin:4px 0 0;font-weight:400}
.row{display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin-top:18px}
.row[hidden]{display:none}

/* ---- buttons ---- */
button{font:inherit;font-size:14px;padding:10px 18px;border-radius:var(--r-sm);border:1px solid var(--stroke);
  background:var(--glass-2);color:var(--ink);cursor:pointer;transition:background .15s,border-color .15s,filter .15s}
button:hover{border-color:var(--stroke-2);background:var(--glass-3)}
button.primary{background:var(--acc);color:var(--acc-ink);border-color:transparent;font-weight:600;
  box-shadow:0 10px 26px -10px color-mix(in srgb,var(--acc) 80%,transparent)}
button.primary:hover{filter:brightness(1.1)}
button.link{border:0;background:transparent;color:var(--mut);padding:6px 9px;font-size:13px;border-radius:8px}
button.link:hover{color:var(--bad);background:rgba(255,125,140,.08)}
button.link.go:hover{color:var(--ink);background:var(--glass-2)}
button:disabled{opacity:.5;cursor:default}

/* ---- output, log ---- */
pre{background:var(--sunk);padding:16px 18px;border:1px solid var(--stroke);border-radius:var(--r-sm);
  direction:ltr;text-align:left;font:12.5px/1.75 var(--mono);white-space:pre-wrap;
  word-break:normal;overflow-wrap:anywhere;max-height:520px;overflow:auto;margin:0}
pre .ln-ok{color:var(--ok)}   pre .ln-warn{color:var(--warn)}
pre .ln-bad{color:var(--bad)} pre .ln-dim{color:var(--dim)}
pre .ln-hdr{color:var(--ink);font-weight:600}
pre .d-add{color:var(--add)} pre .d-del{color:var(--del)}
pre .d-hunk{color:var(--dim)} pre .d-file{color:var(--ink);font-weight:600}
.empty{color:var(--mut);font-size:14px;padding:18px 4px}
details.blk{border-top:1px solid var(--stroke);padding:12px 0}
details.blk:first-of-type{border-top:0}
details.blk summary{display:flex;align-items:center;gap:10px;cursor:pointer;list-style:none;flex-wrap:wrap}
details.blk summary::-webkit-details-marker{display:none}
details.blk summary .grow{flex:1;min-width:0;overflow-wrap:anywhere}
details.blk pre{margin-top:10px;max-height:360px}
details.blk h4{font-size:12px;text-transform:uppercase;letter-spacing:.06em;color:var(--dim);margin:14px 0 6px}
.log{max-height:max(420px,calc(100vh - 300px));overflow:auto;scrollbar-gutter:stable;padding-inline:4px 22px}
#out{max-height:max(420px,calc(100vh - 340px))}
.when{font-size:12.5px;color:var(--mut);white-space:nowrap;font-variant-numeric:tabular-nums}
.cmd{font:12.5px/1.5 var(--mono);direction:ltr;unicode-bidi:isolate}

/* ---- guide ---- */
.steps{counter-reset:s;display:grid;gap:14px}
.step{padding:20px 22px 20px;position:relative}
.step h4{display:flex;align-items:center;gap:10px;margin:0 0 10px;font-size:16px}
.step h4::before{counter-increment:s;content:counter(s);width:26px;height:26px;border-radius:8px;display:grid;place-items:center;
  font-size:13px;background:var(--glass-3);color:var(--ink);flex:none}
.step p,.step li{color:var(--mut);font-size:14px;line-height:1.75}
.step p{margin:0 0 8px}
.step ul{margin:0;padding-inline-start:20px}
.step b{color:var(--ink)}
table.cmp{width:100%;border-collapse:collapse;font-size:14px}
table.cmp th{text-align:start;font-size:12px;color:var(--dim);font-weight:600;padding:0 10px 10px;border-bottom:1px solid var(--stroke)}
table.cmp td{padding:11px 10px;border-bottom:1px solid var(--stroke);vertical-align:top;color:var(--mut)}
table.cmp td:first-child{color:var(--ink);font-weight:600;min-width:110px}
table.cmp td code{white-space:nowrap}
table.cmp tr:last-child td{border-bottom:0}
table.cmp td.yes{color:var(--ok);font-weight:600} table.cmp td.no{color:var(--bad);font-weight:600}
.cmp-wrap{overflow-x:auto}

/* ---- dialog, toast ---- */
dialog{border:1px solid var(--stroke-2);border-radius:var(--r);color:var(--ink);padding:22px;width:min(1000px,94vw);
  background:var(--glass);-webkit-backdrop-filter:var(--blur);backdrop-filter:var(--blur);
  box-shadow:0 30px 80px rgba(0,0,0,.6)}
#edit-dlg{width:min(1680px,calc(100vw - 2*max(28px,2vw)));max-width:none;max-height:calc(100vh - 32px);overscroll-behavior:contain}
html:has(dialog[open]){overflow:hidden}
@media (max-width:640px){#edit-dlg{width:calc(100vw - 32px);padding:16px}}
/* sections stay separate cards: the window is a step darker than its sections */
#edit-dlg{background:var(--bg)}
.sec.glass{border-color:var(--stroke-2)}
.sec + .sec{margin-top:16px}
dialog::backdrop{background:rgba(4,3,10,.6);-webkit-backdrop-filter:blur(4px);backdrop-filter:blur(4px)}
textarea{width:100%;min-height:50vh;resize:vertical;padding:16px;border:1px solid var(--stroke);
  border-radius:var(--r-sm);background:var(--sunk);color:var(--ink);tab-size:4;direction:ltr;text-align:left;
  font:13px/1.65 var(--mono)}
textarea:focus{outline:none;border-color:var(--acc);box-shadow:0 0 0 3px color-mix(in srgb,var(--acc) 22%,transparent)}
#form-card.editing .sec:first-of-type{border-color:var(--acc)}
.toast{position:fixed;left:50%;transform:translateX(-50%);bottom:26px;z-index:80;
  background:rgba(24,22,42,.88);-webkit-backdrop-filter:var(--blur);backdrop-filter:var(--blur);
  border:1px solid var(--stroke-2);border-inline-start:3px solid var(--ok);
  border-radius:var(--r-sm);padding:12px 18px;font-size:14px;max-width:min(560px,92vw);
  box-shadow:0 14px 40px var(--sunk);animation:fade .2s ease}
.toast.bad{border-inline-start-color:var(--bad)}

@media(max-width:900px){
  body,html.pin body{padding-inline-start:0}
  #btn-menu{display:inline-flex}
  #btn-pin{display:none}
  nav.tabs,html.pin nav.tabs,nav.tabs:hover,nav.tabs:focus-within{width:min(270px,82vw);transform:translateX(calc(-100% - 2 * var(--gap)));
    box-shadow:none;background:var(--glass)}
  html[dir=rtl] nav.tabs{transform:translateX(calc(100% + 2 * var(--gap)))}
  html.navopen nav.tabs,html.navopen[dir=rtl] nav.tabs{transform:none;box-shadow:0 0 60px rgba(0,0,0,.7)}
  html.navopen .scrim{display:block;position:fixed;inset:0;z-index:19;background:rgba(4,3,10,.55);
    -webkit-backdrop-filter:blur(3px);backdrop-filter:blur(3px)}
  table.cmp thead{display:none}
  table.cmp,table.cmp tbody,table.cmp tr,table.cmp td{display:block;width:100%}
  table.cmp tr{padding:12px 0;border-bottom:1px solid var(--stroke)}
  table.cmp tr:last-child{border-bottom:0}
  table.cmp td,table.cmp tr:last-child td{border:0;padding:3px 0}
  table.cmp td:first-child{font-size:15px;white-space:normal}
  table.cmp td[data-l]:not(:first-child)::before{content:attr(data-l);display:block;font-size:11.5px;color:var(--dim);font-weight:500}
}
@media(max-width:980px){
  .shead{display:none}
  .slist.withhead .site .lbl{display:block}
  .site{grid-template-columns:1fr 1fr}
  .site .acts{grid-column:1/-1;justify-content:flex-start}
}
@media(max-width:640px){
  .wrap{padding:14px 16px 60px}
  header.bar{padding:12px 14px}
  .tab-head h2{font-size:22px}
  .tile{padding:14px 16px}
  .tile b{font-size:28px}
  .card,.sec{padding:18px 16px}
  .site{grid-template-columns:1fr}
  .route{grid-template-columns:1fr auto;}
  .route .arr{display:none}
  .route .r-path,.route .r-target{grid-column:1/2}
  .route button{grid-column:2/3;grid-row:1/2}
  #log summary{gap:6px 10px}
  #log summary .grow{order:9;flex-basis:100%}
  #log summary .sub{overflow-wrap:anywhere;min-width:0}
}
#news-dlg{width:min(560px,94vw)}
.news-t{margin-top:16px;font-size:12px;text-transform:uppercase;letter-spacing:.06em;color:var(--dim)}
.news{margin-top:8px}
.news-h{font-weight:600;color:var(--ink)}
.news-h .d{color:var(--mut);font-weight:400;font-size:12.5px;margin-inline-start:10px}
.news ul{margin:4px 0 0;padding-inline-start:20px}
.news li{margin:4px 0;line-height:1.65;color:var(--ink)}
#btn-theme{display:inline-flex;align-items:center;gap:6px;padding:5px 11px;border-radius:99px;border:1px solid var(--stroke);
  background:var(--glass-2);color:var(--mut);font-size:12.5px}
#btn-theme:hover{color:var(--ink);background:var(--glass-3)}
#btn-theme svg{width:15px;height:15px}
/* ---- console look: graphite, status dots, addresses in mono ---- */
.dom,.dom a,.site code,.sd-it b,.asum .m,.sd-flow code{font-family:var(--mono);font-weight:500}
.dom{font-size:14px}
.sdot{width:8px;height:8px;border-radius:50%;flex:none;background:var(--ok)}
.sdot.warn{background:var(--warn)}
.sdot.bad{background:var(--bad)}
.sdot.off{background:var(--dim)}

/* ---- sites: list + detail ---- */
.sd-list{padding:0;border-radius:var(--r);overflow:hidden}
.sd-bar{display:flex;flex-wrap:wrap;align-items:center;gap:10px 16px;padding:14px 20px;border-bottom:1px solid var(--stroke)}
.sd-bar input[type=search]{flex:0 1 320px;min-width:180px;padding:9px 12px;border:1px solid var(--stroke);border-radius:var(--r-sm);
  background:var(--sunk);color:var(--ink);font:inherit;font-size:14px;margin:0}
.sd-bar input[type=search]:focus{outline:none;border-color:var(--stroke-2);box-shadow:0 0 0 3px var(--hl)}
.sd-chips{display:flex;flex-wrap:wrap;gap:6px}
.sd-chips button{padding:5px 11px;font-size:12.5px;border-radius:8px;color:var(--mut);background:transparent;border:1px solid var(--stroke)}
.sd-chips button i{display:inline-block;unicode-bidi:isolate;font-style:normal;font-family:var(--mono);font-size:11.5px;color:var(--dim);margin-inline-start:6px}
.sd-chips button.on{color:var(--ink);border-color:var(--stroke-2);background:var(--glass-3)}
.sd-sort{margin-inline-start:auto;padding:6px 10px;font-size:12.5px;border-radius:8px;color:var(--ink);background:var(--glass-2);border:1px solid var(--stroke);cursor:pointer}
.sd-sort:focus{outline:none;border-color:var(--stroke-2)}
.sd-drag{display:inline-flex;align-items:center;justify-content:center;color:var(--dim);cursor:grab;user-select:none;opacity:.55;transition:opacity .15s,color .15s}
.sd-it:hover .sd-drag{opacity:1;color:var(--mut)}
.sd-it.dragging{opacity:.4}
.sd-it.drop-above{box-shadow:inset 0 2px 0 var(--acc)}
.sd-it.drop-below{box-shadow:inset 0 -2px 0 var(--acc)}
.r-rw{flex:1 1 180px;min-width:150px;padding:4px 8px;font-size:12px;font-family:var(--mono);border:1px solid var(--stroke);border-radius:7px;background:var(--glass);color:var(--ink)}
.r-rw:focus{outline:none;border-color:var(--stroke-2)}
.sd-rt .rw-b{font-style:normal;font-size:11px;color:var(--acc);opacity:.9;margin-inline-start:4px}
.sd-th,.sd-it{display:grid;grid-template-columns:16px 10px minmax(180px,1.1fr) minmax(0,1.6fr) minmax(110px,.55fr) minmax(0,.8fr) 16px;
  gap:18px;align-items:center}
.sd-th{padding:11px 20px;font-size:12.5px;font-weight:500;color:var(--mut);background:var(--glass-2);border-bottom:1px solid var(--stroke-2)}
.sd-it{width:100%;padding:13px 20px;border:0;border-bottom:1px solid var(--stroke);border-radius:0;background:transparent;
  text-align:start;color:var(--ink);font-size:13.5px;font-weight:400;cursor:pointer;box-sizing:border-box}
.sd-it:focus-visible{outline:2px solid var(--acc);outline-offset:-2px}
.sd-items .sd-it:last-of-type{border-bottom:0}
.sd-it:hover{background:var(--glass-2)}
.sd-it.on{background:var(--glass-3)}
.sd-it[hidden]{display:none}
.sd-it > span{min-width:0}
.dom-row{display:flex;align-items:center;gap:5px;min-width:0}
.c-dom b{display:block;min-width:0;font-family:var(--mono);font-weight:500;font-size:13.5px;direction:ltr;text-align:left;
  overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
html[dir=rtl] .c-dom b{text-align:right}
.sd-open{flex:none;display:inline-flex;align-items:center;justify-content:center;width:22px;height:22px;border-radius:6px;
  color:var(--dim);border:1px solid transparent;text-decoration:none;transition:color .15s,background .15s,border-color .15s}
.sd-open:hover{color:var(--acc);background:color-mix(in srgb,var(--acc) 12%,var(--glass-2));border-color:color-mix(in srgb,var(--acc) 45%,transparent)}
.sd-open svg,.sd-rt svg,.sd-rt-a svg{width:12px;height:12px;flex:none}
.c-dom small{display:block;color:var(--mut);font-size:12px;margin-top:2px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.c-be{color:var(--mut);font-size:12.5px;line-height:1.6}
.c-be code{font-family:var(--mono);color:var(--ink);font-size:12.5px;background:none;padding:0}
.c-be .w{display:block;color:var(--warn);margin-top:4px}
.sd-rts{display:flex;flex-wrap:wrap;gap:6px;margin-top:6px}
.sd-rt{display:inline-flex;align-items:center;gap:5px;padding:3px 9px;border-radius:7px;font-family:var(--mono);font-size:12px;
  line-height:1.4;color:var(--ink);background:var(--glass-2);border:1px solid var(--stroke);text-decoration:none;max-width:100%;
  transition:border-color .15s,background .15s,color .15s}
.sd-rt span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.sd-rt em{font-style:normal;color:var(--dim);font-size:11px;flex:none}
.sd-rt svg{color:var(--dim)}
a.sd-rt{color:var(--acc);background:color-mix(in srgb,var(--acc) 12%,var(--glass-2));border-color:color-mix(in srgb,var(--acc) 45%,transparent)}
a.sd-rt em{color:color-mix(in srgb,var(--acc) 75%,var(--mut))}
a.sd-rt svg{color:var(--acc)}
a.sd-rt:hover{background:color-mix(in srgb,var(--acc) 22%,var(--glass-2));border-color:var(--acc);color:var(--ink);text-decoration:none}
a.sd-rt:hover svg{color:var(--acc)}
.sd-rt.warn{border-color:var(--warn);color:var(--warn);background:rgba(255,194,77,.08)}
.sd-rt.warn svg{color:var(--warn)}
.sd-rt.inb{color:var(--mut);background:transparent;border-style:dashed;cursor:default}
.sd-rt.inb:hover{background:transparent;border-color:var(--stroke);color:var(--mut)}
.sd-rt.named{font-family:inherit;font-weight:500}
.sd-rt-a{display:inline-flex;align-items:center;gap:4px;color:var(--acc);text-decoration:none;border-bottom:1px dashed color-mix(in srgb,var(--acc) 55%,transparent)}
.sd-rt-a code{color:var(--acc)}
.sd-rt-a:hover,.sd-rt-a:hover code{color:var(--ink);border-bottom-color:var(--acc)}
.sd-flow .rt{display:flex;flex-wrap:wrap;align-items:center;gap:6px 10px;justify-content:space-between}
.sd-flow .rt-main{display:inline-flex;flex-wrap:wrap;align-items:center;gap:5px;min-width:0}
.sd-flow .rt-ctl{display:inline-flex;flex-wrap:nowrap;align-items:center;gap:6px;flex:none;max-width:100%}
input[type=text].rt-lbl{width:120px;padding:3px 9px;font-size:12px;line-height:1.4;border-radius:8px;background:var(--sunk);border:1px solid var(--stroke);color:var(--ink);direction:inherit;text-align:start;box-shadow:none}
input[type=text].rt-lbl:focus{border-color:var(--acc);box-shadow:none}
.rt-chk{display:inline-flex;align-items:center;gap:6px;padding:3px 10px;border:1px solid var(--stroke);border-radius:8px;
  background:var(--sunk);color:var(--mut);font-size:12px;line-height:1.4;cursor:pointer;user-select:none;flex:none;margin:0;
  transition:border-color .15s,background .15s,color .15s}
.rt-chk:hover{color:var(--ink);border-color:var(--stroke-2)}
.rt-chk:has(input:checked){color:var(--ink);background:color-mix(in srgb,var(--acc) 14%,var(--glass-2));border-color:color-mix(in srgb,var(--acc) 55%,transparent)}
.rt-chk input{width:13px;height:13px;margin:0;accent-color:var(--acc);cursor:pointer;flex:none}
.rt-tog{display:inline-flex;align-items:center;gap:5px;padding:3px 10px;border:1px solid color-mix(in srgb,var(--bad) 45%,transparent);border-radius:8px;background:color-mix(in srgb,var(--bad) 12%,var(--glass-2));color:var(--bad);font-size:11.5px;font-weight:500;cursor:pointer;user-select:none;transition:background .15s,border-color .15s,color .15s}
.rt-tog:hover{border-color:color-mix(in srgb,var(--bad) 70%,transparent)}
.rt-tog.on{color:var(--ok);border-color:color-mix(in srgb,var(--ok) 45%,transparent);background:color-mix(in srgb,var(--ok) 12%,var(--glass-2))}
.rt-tog.on:hover{border-color:color-mix(in srgb,var(--ok) 70%,transparent)}
.rt.is-off .rt-main{opacity:.45}
.sd-it.is-off{opacity:.68;background:color-mix(in srgb,var(--bad) 9%,transparent);box-shadow:inset 3px 0 0 var(--bad)}
.sd-it.is-off .c-dom b,.sd-it.is-off .c-dom small,.sd-it.is-off .c-be,.sd-it.is-off .c-cert{opacity:.65}
.sd-h.is-off{border-color:color-mix(in srgb,var(--bad) 50%,transparent);background:color-mix(in srgb,var(--bad) 8%,var(--glass))}
.sd-h.is-off .sd-flow{opacity:.5}
.sd-rt.is-off{opacity:.55;color:var(--bad);border-color:color-mix(in srgb,var(--bad) 45%,transparent);background:color-mix(in srgb,var(--bad) 10%,var(--glass-2))}
.path-open-row{display:flex;flex-wrap:wrap;align-items:center;gap:6px;margin-top:8px}
.path-open-row input[type=text].rt-lbl[hidden]{display:none}
.c-cert{color:var(--mut);font-size:12.5px}
.c-cert.warn{color:var(--warn)}
.c-cert.bad{color:var(--bad)}
.c-tags{display:flex;gap:6px;flex-wrap:wrap}
.c-tags .tag{margin:0}
.sd-it .chev{width:16px;height:16px;color:var(--dim)}
html[dir=rtl] .sd-it .chev{transform:scaleX(-1)}
.sd-none{color:var(--dim);font-size:13px;padding:16px 20px}
#dlist-wrap:not(:empty){margin-top:24px}
/* edit drawer: slides in from the end side, the list stays behind it */
.sd-drawer{position:fixed;top:0;bottom:0;inset-inline-end:0;z-index:60;width:min(94vw,max(1120px,56vw));background:var(--bg);
  border-inline-start:1px solid var(--stroke-2);overflow:auto;overscroll-behavior:contain;padding:0 28px;
  transform:translateX(100%);visibility:hidden;transition:transform .22s ease-out,visibility .22s}
html[dir=rtl] .sd-drawer{transform:translateX(-100%)}
html.sdopen .sd-drawer{transform:none;visibility:visible}
.sd-scrim{position:fixed;inset:0;z-index:59;background:rgba(0,0,0,.5);opacity:0;pointer-events:none;transition:opacity .2s}
html.sdopen .sd-scrim{opacity:1;pointer-events:auto}
html.sdopen{overflow:hidden}
.sd-dbar{position:sticky;top:0;z-index:3;display:flex;align-items:center;gap:12px;padding:16px 0;margin-bottom:16px;
  background:var(--bg);border-bottom:1px solid var(--stroke)}
.sd-dbar .sdot{width:10px;height:10px}
.sd-dbar .dom{font-size:16px}
.sd-dbar .sname{margin:0}
.sd-dbar .acts{display:flex;gap:6px;flex-wrap:wrap}
.sd-h{padding:16px 20px;border-radius:var(--r);margin-bottom:16px}
.sd-tags{display:flex;flex-wrap:wrap;gap:6px;align-items:center}
.sd-tags .ssl{display:inline-flex;align-items:center;gap:6px}
.sd-tags .tag{margin:0}
.sd-flow{margin-top:12px;padding-top:12px;border-top:1px solid var(--stroke);font-size:13.5px;display:grid;gap:4px}
#sd-form #form-card .stp,#sd-form #form-card .tab-head{display:none}
#sd-form .formnav{position:sticky;bottom:0;z-index:3;margin:16px 0 0;padding:14px 0;background:var(--bg);border-top:1px solid var(--stroke)}
@media (max-width:900px){
  .sd-th{display:none}
  .sd-it{grid-template-columns:10px minmax(0,1fr) auto;gap:8px 12px}
  .c-tags,.sd-it .chev{display:none}
  .c-dom{grid-column:2;grid-row:1}
  .c-cert{grid-column:3;grid-row:1;white-space:nowrap}
  .c-be{grid-column:2/-1;grid-row:2}
  .c-be:not(:has(.sd-rts,.w)){display:none}
  .sd-drawer{width:100vw;padding:0 16px}
}

/* ---- add: three steps + live summary ---- */
.addgrid{display:block}
.asum{display:grid;grid-template-columns:minmax(0,1.1fr) minmax(0,1fr);gap:12px 24px;margin:0 0 16px;padding:16px 20px;
  border-radius:var(--r);border:1px solid var(--stroke-2);background:var(--glass-2)}
.asum h3{grid-column:1/-1;margin:0;font-size:13px;font-weight:500;color:var(--mut);text-transform:none;letter-spacing:0}
.asum .brw{min-width:0;padding:12px 14px;border-radius:var(--r-sm);background:var(--sunk);border:1px solid var(--stroke)}
.asum .brw .u{font-family:var(--mono);font-size:13px;color:var(--ink);direction:ltr;text-align:left;overflow-wrap:anywhere}
.asum .brw .p{font-size:13px;color:var(--mut);margin-top:6px;line-height:1.6}
.asum .brw .r{font-family:var(--mono);font-size:12px;color:var(--mut);direction:ltr;text-align:left;margin-top:4px;overflow-wrap:anywhere}
.asum dl{display:flex;flex-wrap:wrap;align-content:start;gap:8px 22px;margin:0;font-size:13px}
.asum dl div{display:flex;gap:8px;min-width:0}
.asum dt{color:var(--dim)}
.asum dd{margin:0;color:var(--ink);overflow-wrap:anywhere}
.asum .m{font-family:var(--mono);direction:ltr;unicode-bidi:isolate}
.asum .dash{color:var(--dim)}
#add:not([data-step]) .asum{display:none}
@media (max-width:900px){ .asum{grid-template-columns:minmax(0,1fr)} }
.stp{display:flex;gap:8px;margin:0 0 16px;flex-wrap:wrap}
.stp button{display:flex;align-items:center;gap:10px;padding:8px 14px 8px 8px;border-radius:var(--r-sm);font-size:13.5px;
  color:var(--mut);background:transparent;border:1px solid var(--stroke)}
html[dir=rtl] .stp button{padding:8px 8px 8px 14px}
.stp i{font-style:normal;width:24px;height:24px;border-radius:7px;display:grid;place-items:center;font-size:12.5px;
  background:var(--glass-3);color:var(--mut);font-family:var(--mono)}
.stp button.on{color:var(--ink);border-color:var(--stroke-2);background:var(--glass-2)}
.stp button.on i{background:var(--acc);color:var(--acc-ink)}
.stp button.done i{color:var(--ok)}
#add:not([data-step]) .stp,#add:not([data-step]) #stp-back,#add:not([data-step]) #stp-next{display:none}
#add[data-step="1"] [data-st]:not([data-st="1"]),
#add[data-step="2"] [data-st]:not([data-st="2"]),
#add[data-step="3"] [data-st]:not([data-st="3"]){display:none}
#add[data-step="1"] #btn-add,#add[data-step="2"] #btn-add,#add[data-step="1"] #stp-back,#add[data-step="3"] #stp-next{display:none}
#add[data-step] .sec + .sec{margin-top:16px}
#add[data-step] #routes-sec,#add[data-step] [data-st="2"] ~ [data-st="2"]{margin-top:16px}
/* kind choice: big cards with an icon and one line */
#f-kind.kcards{display:grid;grid-template-columns:repeat(auto-fit,minmax(190px,1fr));gap:10px}
#f-kind.kcards label{display:block;position:relative;padding:16px;border-radius:var(--r-sm);border:1px solid var(--stroke-2);background:var(--glass-2)}
#f-kind.kcards label:has(input:checked){border-color:var(--acc);background:var(--glass-3);box-shadow:inset 0 0 0 1px var(--acc)}
#f-kind.kcards input{position:absolute;opacity:0;pointer-events:none}
#f-kind.kcards label[hidden]{display:none}
#f-kind.kcards label:has(input:focus-visible){outline:2px solid var(--acc);outline-offset:2px}
#f-kind .kc{display:grid;gap:4px}
#f-kind .ki{width:22px;height:22px;color:var(--mut);margin-bottom:6px}
#f-kind label:has(input:checked) .ki{color:var(--acc)}
#f-kind .kc b{font-size:14px;font-weight:600;color:var(--ink)}
#f-kind .kc small{font-size:12.5px;line-height:1.55;color:var(--mut)}
#form-card.editing #f-kind.kcards{grid-template-columns:repeat(auto-fit,minmax(150px,1fr))}
#form-card.editing #f-kind .kc small,#form-card.editing #f-kind .ki{display:none}
#add.direct-mode[data-step="2"] #btn-add{display:inline-flex}
#add.direct-mode[data-step="2"] #stp-next,#add.direct-mode #stp [data-go="3"]{display:none}
</style>
</head>
<body>
<div class="bg"><i></i><i></i><i></i></div>
<div class="wrap">

<header class="bar glass">
  <button type="button" class="link go" id="btn-menu" aria-controls="tabs" aria-expanded="false">
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M4 7h16M4 12h16M4 17h16"/></svg></button>
  <div class="brand">
    <div class="logo" aria-hidden="true">
      <svg width="22" height="22" viewBox="0 0 24 24" fill="none">
        <rect x="3" y="4" width="18" height="6" rx="2" stroke="#fff" stroke-width="1.8"/>
        <rect x="3" y="14" width="18" height="6" rx="2" stroke="#fff" stroke-width="1.8"/>
        <circle cx="7" cy="7" r="1.2" fill="#fff"/><circle cx="7" cy="17" r="1.2" fill="#fff"/>
      </svg>
    </div>
    <div><h1>Smart Caddy</h1><div class="sub" data-t="tagline">Reverse proxy control panel</div></div>
  </div>
  <span class="srv" id="srv" hidden><span class="ic" id="srv-icon"></span><span class="nm" id="srv-name"></span></span>
  <span class="pill"><span class="dot" id="dot"></span><span id="status" data-t="checking">checking</span></span>
  <span class="pill ltr" id="meta"></span>
  <span class="grow"></span>
  <button type="button" id="btn-theme"></button>
  <div class="lang"><button type="button" data-lang="fa">فارسی</button><button type="button" data-lang="en">EN</button></div>
  <button class="link" id="btn-out" data-t="sign_out">Sign out</button>
</header>

<nav class="tabs glass" id="tabs" role="tablist">
  <button type="button" id="btn-pin">
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 17v5M9 3h6l-1 7 4 3v2H6v-2l4-3z"/></svg></button>
  <span class="hr"></span>
  <button type="button" data-tab="overview" role="tab">
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="9" rx="2"/><rect x="14" y="3" width="7" height="5" rx="2"/><rect x="14" y="12" width="7" height="9" rx="2"/><rect x="3" y="16" width="7" height="5" rx="2"/></svg>
    <span data-t="tab_overview">Overview</span></button>
  <button type="button" data-tab="sites" role="tab">
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/></svg>
    <span data-t="tab_sites">Sites</span><span class="badge" id="b-sites">0</span></button>
  <button type="button" data-tab="add" role="tab">
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M12 8v8M8 12h8"/></svg>
    <span id="tab-add-label" data-t="tab_add">Add site</span></button>
  <button type="button" data-tab="certs" role="tab">
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="10" width="16" height="11" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3"/><circle cx="12" cy="15.5" r="1.5"/></svg>
    <span data-t="tab_certs">Certificates</span></button>
  <button type="button" data-tab="reality" role="tab" id="tab-btn-reality" hidden>
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l7 3v5c0 4.5-3 8.3-7 10-4-1.7-7-5.5-7-10V6l7-3z"/><path d="M9 12l2 2 4-4"/></svg>
    <span data-t="tab_reality">Reality</span></button>
  <button type="button" data-tab="caddyfile" role="tab" id="tab-btn-caddyfile" hidden>
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z"/><path d="M14 3v5h5M12 12v6M9 15l3 3 3-3"/></svg>
    <span data-t="tab_caddyfile">Import</span><span class="badge warn" id="b-cf">0</span></button>
  <button type="button" data-tab="guide" role="tab">
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M17.5 19a4.5 4.5 0 1 0-1.4-8.8A6 6 0 0 0 4.5 12 3.5 3.5 0 0 0 6 19z"/></svg>
    <span data-t="tab_guide">Cloudflare CDN</span></button>
  <button type="button" data-tab="diag" role="tab">
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M22 12h-4l-3 9L9 3l-3 9H2"/></svg>
    <span data-t="tab_diag">Diagnostics</span><span class="badge new" id="b-diag" hidden>•</span></button>
  <button type="button" data-tab="log" role="tab">
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg>
    <span data-t="tab_log">Activity</span></button>
  <button type="button" data-tab="settings" role="tab">
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/></svg>
    <span data-t="tab_settings">Settings</span></button>
</nav>
<div class="scrim" id="scrim"></div>
<div class="sd-scrim" id="sd-scrim"></div>
<aside class="sd-drawer" id="sd-drawer" role="dialog" aria-modal="true" aria-labelledby="sd-dtitle">
  <div class="sd-dbar" id="sd-dbar"></div>
  <div id="sd-head"></div>
  <div id="sd-form"></div>
</aside>

<main>

<!-- ============================================================ overview -->
<section class="tab" id="tab-overview">
  <div class="tab-head"><div class="txt"><h2 data-t="tab_overview">Overview</h2><p data-t="tab_overview_d"></p></div></div>
  <div class="tiles">
    <div class="tile glass blue"><span data-t="tile_sites">Sites</span><b id="t-sites">&ndash;</b><small data-t="tile_sites_s"></small></div>
    <div class="tile glass ok"><span data-t="tile_certs">Certificates</span><b id="t-certs">&ndash;</b><small data-t="tile_certs_s"></small></div>
    <div class="tile glass" id="t-exp-tile"><span data-t="tile_exp">Expiring &lt; 21 days</span><b id="t-exp">&ndash;</b><small data-t="tile_exp_s"></small></div>
    <div class="tile glass" id="t-cf-tile"><span data-t="tile_cf">Unmanaged in Caddyfile</span><b id="t-cf">&ndash;</b><small data-t="tile_cf_s"></small></div>
  </div>

  <div class="note warn" id="cf-note" hidden style="margin-top:16px"><span id="cf-note-text"></span>
    <button type="button" class="link go" data-goto="settings" data-t="cf_note_go">Open Settings</button></div>
  <div class="card glass" id="ports-note" hidden style="margin-top:16px">
    <h3 data-t="heads_up">Heads up</h3>
    <p id="ports-text" style="margin:0;font-size:14px;line-height:1.75;color:var(--mut)"></p>
  </div>

  <div class="ov">
    <div class="card glass ov-certs"><div class="h2row"><h3 data-t="ov_certs">Certificates by days left</h3><span class="grow"></span>
      <button type="button" class="link go" data-goto="certs" data-t="ov_all">See all</button></div><div id="ov-certs"></div></div>
    <div class="card glass"><div class="h2row"><h3 data-t="ov_svc">Services and ports</h3></div><div id="ov-svc"></div></div>
    <div class="card glass ov-log"><div class="h2row"><h3 data-t="ov_log">Last changes</h3><span class="grow"></span>
      <button type="button" class="link go" data-goto="log" data-t="ov_log_all">Full log</button></div><div id="ov-log"></div></div>
  </div>

  <div class="quick">
    <button type="button" class="qa glass" data-goto="add">
      <span class="ic"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg></span>
      <span><b data-t="qa_add">Add a site</b><span data-t="qa_add_d"></span></span></button>
    <button type="button" class="qa glass" data-goto="guide">
      <span class="ic"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M17.5 19a4.5 4.5 0 1 0-1.4-8.8A6 6 0 0 0 4.5 12 3.5 3.5 0 0 0 6 19z"/></svg></span>
      <span><b data-t="qa_cdn">Hide a config behind Cloudflare</b><span data-t="qa_cdn_d"></span></span></button>
    <button type="button" class="qa glass" id="qa-doctor">
      <span class="ic"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M22 12h-4l-3 9L9 3l-3 9H2"/></svg></span>
      <span><b data-t="qa_doctor">Run a full check</b><span data-t="qa_doctor_d"></span></span></button>
  </div>
</section>

<!-- ============================================================ sites -->
<section class="tab" id="tab-sites">
  <div class="tab-head"><div class="txt"><h2 data-t="tab_sites">Sites</h2><p data-t="tab_sites_d"></p></div>
    <button type="button" class="primary" data-goto="add" data-t="qa_add">Add a site</button></div>
  <div id="sites"><div class="empty glass card" data-t="loading">Loading…</div></div>
</section>

<!-- ============================================================ certificates -->
<section class="tab" id="tab-reality">
  <div class="tab-head"><div class="txt"><h2 data-t="tab_reality">Reality</h2><p data-t="rl_d"></p></div>
    <button type="button" id="rl-sync" data-t="rl_sync">Sync now</button></div>
  <div class="note" id="rl-note" hidden></div>
  <div class="card glass" id="rl-sni" hidden style="margin-bottom:16px">
    <h3 data-t="rl_sni_t">Caddy's SNI router</h3>
    <div class="hint" data-th="rl_sni_d"></div>
    <div class="row"><button type="button" class="primary" id="rl-sni-on" data-t="rl_sni_on">Turn it on</button>
      <span class="hint" id="rl-sni-state" style="margin:0"></span></div>
  </div>
  <div id="reality"><div class="empty glass card" data-t="loading">Loading…</div></div>
  <div class="card glass" style="margin-top:16px"><h3 data-t="rl_how">How it works</h3><div class="hint" data-th="rl_how_d"></div>
    <div class="row" id="rl-off-row" hidden><button type="button" class="link" id="rl-sni-off" data-t="rl_sni_off">Turn Caddy's SNI router off</button></div></div>
</section>

<section class="tab" id="tab-certs">
  <div class="tab-head"><div class="txt"><h2 data-t="tab_certs">Certificates</h2><p data-t="tab_certs_d"></p></div></div>
  <div id="certs"><div class="empty glass card" data-t="loading">Loading…</div></div>
</section>

<!-- ============================================================ add / edit -->
<section class="tab" id="tab-add">
  <div class="tab-head"><div class="txt"><h2 id="form-title" data-t="form_add">Add a site</h2><p data-t="tab_add_d"></p></div></div>
  <div class="addgrid"><div id="form-slot">
  <div id="form-card">
  <form id="add" autocomplete="off">
    <div class="stp" id="stp">
      <button type="button" data-go="1"><i>1</i><span data-t="st_1">Site type</span></button>
      <button type="button" data-go="2"><i>2</i><span data-t="st_2">Domain and backend</span></button>
      <button type="button" data-go="3"><i>3</i><span data-t="st_3">Certificate and options</span></button>
    </div>
    <div class="asum" id="asum"></div>
    <div class="note" id="edit-note" hidden></div>
    <div class="note info" id="sni-note" hidden></div>
    <div class="note warn" id="rw-sum" hidden></div>
    <div class="note" id="drop-note" hidden><span id="drop-text"></span>
      <button type="button" class="link" id="drop-raw" data-t="open_code">Edit as code</button></div>

    <div class="sec glass kindbox full-only" data-st="1">
      <p class="what" data-t="what_t">What are you putting online?</p>
      <div class="pills kcards" id="f-kind">
        <label><input type="radio" name="fkind" value="web" checked><span class="kc"><svg class="ki" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3.5 3 14.5 0 18M12 3c-3 3.5-3 14.5 0 18"/></svg><b data-t="k_web">Website or app</b><small data-t="k_web_d"></small></span></label>
        <label><input type="radio" name="fkind" value="panel"><span class="kc"><svg class="ki" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="16" rx="2.5"/><path d="M3 9h18M8 9v11"/></svg><b data-t="k_panel">x-ui panel</b><small data-t="k_panel_d"></small></span></label>
        <label><input type="radio" name="fkind" value="inbound"><span class="kc"><svg class="ki" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M17.5 19a4.5 4.5 0 1 0-1.4-8.8A6 6 0 0 0 4.5 12 3.5 3.5 0 0 0 6 19z"/></svg><b data-t="k_inbound">Xray config</b><small data-t="k_inbound_d"></small></span></label>
        <label id="k-direct"><input type="radio" name="fkind" value="direct"><span class="kc"><svg class="ki" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14M13 6l6 6-6 6"/></svg><b data-t="k_direct">Xray config directly on 443</b><small data-t="k_direct_d"></small></span></label>
      </div>
      <div class="row" id="xui-row" hidden>
        <button type="button" class="primary" id="btn-xui" data-t="xui_fill">Fill in from x-ui on this server</button>
        <span class="hint" style="margin:0" data-t="xui_fill_h"></span>
      </div>
      <div class="note" id="xui-note" hidden style="margin:14px 0 0"></div>
      <details class="howto" id="howto" open><summary data-t="howto_t">How to fill this in</summary><div id="howto-body"></div></details>
    </div>

    <div class="sec glass" id="direct-box" data-st="2" hidden>
      <label for="d-ib" data-t="d_pick">Which x-ui inbound?</label>
      <select id="d-ib"></select>
      <div class="hint" id="d-hint"></div>
      <div class="note" id="d-note" hidden style="margin:12px 0 0"></div>
    </div>

    <fieldset class="sec glass" data-st="2">
      <legend><span class="num">1</span><span data-t="sec_basic">Address and backend</span></legend>
      <p class="sec-d" data-t="sec_basic_d"></p>
      <div class="grid">
        <div>
          <label for="f-domain" data-t="f_domain">Domain</label>
          <input type="text" id="f-domain" placeholder="panel.example.com" required>
          <div class="hint" data-th="f_domain_h"></div>
        </div>
        <div>
          <label for="f-name"><span data-t="f_name">Name</span> <span class="opt" data-t="optional">(optional)</span></label>
          <input type="text" id="f-name" maxlength="60" list="name-list" autocomplete="off">
          <datalist id="name-list"></datalist>
          <div class="hint" data-t="f_name_h"></div>
        </div>
        <div class="full-only">
          <label for="f-target" data-t="f_target">Main backend</label>
          <input type="text" id="f-target" placeholder="8088" required>
          <div class="hint" data-th="f_target_h"></div>
        </div>
        <div class="full-only">
          <label for="f-path"><span data-t="f_path">Path prefix</span> <span class="opt" data-t="optional">(optional)</span></label>
          <input type="text" id="f-path" placeholder="/secret-path">
          <div class="path-open-row"><label class="rt-chk"><input type="checkbox" id="f-path-open" checked><span data-t="rr_open">Openable</span></label><input type="text" id="f-path-lbl" class="rt-lbl" maxlength="40" placeholder="Name (optional)"></div>
          <div class="hint" data-t="f_path_h"></div>
        </div>
      </div>
    </fieldset>

    <div class="sec glass" id="sni-box" data-st="2" hidden>
      <p class="what" data-t="sb_t">This name belongs to an Xray config</p>
      <p class="sec-d" id="sb-d"></p>
      <div class="note warn" id="sb-nofb" hidden data-t="sb_nofb"></div>
      <div class="sbopts">
        <label><input type="radio" name="sbk" value="redirect" checked><span data-t="sb_redir">Send them to another site</span></label>
        <input type="text" id="sb-url" class="ltr" dir="ltr" placeholder="https://www.google.com">
        <label><input type="radio" name="sbk" value="app"><span data-t="sb_app">Show a site or app on this server</span></label>
        <input type="text" id="sb-app" class="ltr" dir="ltr" placeholder="8088">
        <label><input type="radio" name="sbk" value="none"><span data-t="sb_none">Show nothing (empty page, 404)</span></label>
      </div>
      <button type="button" class="link" id="sb-full" data-t="sb_full">Show the full form</button>
    </div>

    <fieldset class="sec glass full-only" data-st="2">
      <legend><span class="num">2</span><span data-t="f_routes">Routes</span> <span class="opt sub" data-t="optional">(optional)</span></legend>
      <p class="sec-d" data-th="f_routes_h"></p>
      <div id="routes"></div>
      <div class="routes-empty" id="routes-empty" data-t="routes_none">No routes - every request goes to the main backend.</div>
      <button type="button" id="btn-route" data-t="add_route">+ Add route</button>
      <div class="hint" data-th="route_auto"></div>
    </fieldset>

    <fieldset class="sec glass full-only" data-st="3">
      <legend><span class="num">3</span><span data-t="sec_opts">Certificate and options</span></legend>
      <p class="sec-d" data-t="sec_opts_d"></p>
      <div class="grid">
        <div>
          <label for="f-cert" data-t="f_cert">SSL certificate</label>
          <select id="f-cert">
            <option value="caddy" data-t="cert_caddy">Caddy</option>
            <option value="cloudflare" data-t="cert_cf">Caddy - Cloudflare DNS</option>
            <option value="certbot" data-t="cert_certbot">certbot</option>
            <option value="internal" data-t="cert_internal">Self-signed</option>
          </select>
          <div class="hint" data-t="f_cert_h"></div>
        </div>
        <div>
          <label for="f-host"><span data-t="f_host">Host header</span> <span class="opt" data-t="optional">(optional)</span></label>
          <input type="text" id="f-host" placeholder="127.0.0.1">
          <div class="hint" data-th="f_host_h"></div>
        </div>
      </div>
    </fieldset>

    <fieldset class="sec glass full-only" data-st="3">
      <legend><span class="num">4</span><span data-t="sec_mode">Site type</span></legend>
      <p class="sec-d" data-t="sec_mode_d"></p>
      <div class="checks">
        <label><input type="checkbox" id="f-panel">
          <span><b data-t="c_panel">Admin panel</b><div class="hint" data-t="c_panel_h"></div></span></label>
        <label><input type="checkbox" id="f-notls">
          <span><b data-t="c_notls">Plain HTTP</b><div class="hint" data-t="c_notls_h"></div></span></label>
        <label><input type="checkbox" id="f-xray">
          <span><b data-t="c_xray">Behind Xray</b><div class="hint" data-t="c_xray_h"></div></span></label>
      </div>
    </fieldset>

    <details class="sec glass full-only" id="sec-extra" data-st="3">
      <summary><span class="num">5</span><span data-t="sec_extra">Extra Caddy lines</span> <span class="opt sub" data-t="optional">(optional)</span></summary>
      <p class="sec-d" data-th="sec_extra_d"></p>
      <textarea id="f-extra" class="ltr" dir="ltr" spellcheck="false" autocomplete="off" placeholder="header -Server"></textarea>
      <div class="xtra-more">
        <label for="f-aliases"><span data-t="f_aliases">Other names for this site</span> <span class="opt" data-t="optional">(optional)</span></label>
        <input type="text" id="f-aliases" class="ltr" dir="ltr" spellcheck="false" autocomplete="off" placeholder="www.example.com">
        <div class="hint" data-th="f_aliases_h"></div>
        <div class="checks">
          <label><input type="checkbox" id="f-noenc">
            <span><b data-t="c_noenc">No compression</b><div class="hint" data-t="c_noenc_h"></div></span></label>
        </div>
        <label for="f-blocks"><span data-t="f_blocks">Other blocks in this file</span> <span class="opt" data-t="optional">(optional)</span></label>
        <div class="hint" data-th="f_blocks_h"></div>
        <textarea id="f-blocks" class="ltr" dir="ltr" spellcheck="false" autocomplete="off" placeholder="http://example.com {&#10;&#9;handle /check.txt { ... }&#10;&#9;handle { redir https://{host}{uri} }&#10;}"></textarea>
      </div>
    </details>

    <div class="row formnav">
      <button type="button" id="stp-back" data-t="st_back">Back</button>
      <button type="button" class="primary" id="stp-next" data-t="st_next">Next</button>
      <button type="submit" class="primary" id="btn-add" data-t="btn_add">Add site</button>
      <button type="button" class="link" id="btn-cancel" data-t="cancel" hidden>Cancel</button>
    </div>
  </form>
  <div class="card glass" id="form-out-card" hidden style="margin-top:16px">
    <h3 id="form-out-title" data-t="output">Output</h3>
    <pre id="form-out"></pre>
  </div>
  </div>
  </div>
  </div>
</section>

<!-- ============================================================ caddyfile import -->
<section class="tab" id="tab-caddyfile">
  <div class="tab-head"><div class="txt"><h2 data-t="cf_title">Found in Caddyfile</h2><p data-t="cf_hint"></p></div>
    <button type="button" class="primary" id="btn-import-all" data-t="import_all" hidden>Import all</button></div>
  <div class="card glass" id="cf-card"><div id="cf-list"></div></div>
</section>

<!-- ============================================================ guide -->
<section class="tab" id="tab-guide">
  <div class="tab-head"><div class="txt"><h2 data-t="g_title">Hide your server behind Cloudflare</h2><p data-t="g_intro"></p></div></div>

  <div class="card glass">
    <h3 data-t="g_which">Which configs can go through Cloudflare</h3>
    <div class="cmp-wrap"><table class="cmp">
      <thead><tr><th data-t="g_th_type">Transport</th><th data-t="g_th_cdn">Through CDN</th><th data-t="g_th_route">Route type here</th><th data-t="g_th_note">Notes</th></tr></thead>
      <tbody>
        <tr><td>XHTTP</td><td class="yes" data-t="g_yes">Yes</td><td><code>XHTTP / gRPC (h2c)</code></td><td data-th="g_n_xhttp"></td></tr>
        <tr><td>gRPC</td><td class="yes" data-t="g_yes">Yes</td><td><code>XHTTP / gRPC (h2c)</code></td><td data-th="g_n_grpc"></td></tr>
        <tr><td>WebSocket</td><td class="yes" data-t="g_yes">Yes</td><td><code>HTTP / WS / HTTPUpgrade</code></td><td data-th="g_n_ws"></td></tr>
        <tr><td>HTTPUpgrade</td><td class="yes" data-t="g_yes">Yes</td><td><code>HTTP / WS / HTTPUpgrade</code></td><td data-th="g_n_hu"></td></tr>
        <tr><td>Reality · TCP · Hysteria2 · Shadowsocks</td><td class="no" data-t="g_no">No</td><td>&ndash;</td><td data-th="g_n_no"></td></tr>
      </tbody>
    </table></div>
  </div>

  <div class="steps" style="margin-top:16px">
    <div class="step glass"><h4 data-t="g_s1_t"></h4><div data-th="g_s1"></div></div>
    <div class="step glass"><h4 data-t="g_s2_t"></h4><div data-th="g_s2"></div></div>
    <div class="step glass"><h4 data-t="g_s3_t"></h4><div data-th="g_s3"></div></div>
    <div class="step glass"><h4 data-t="g_s4_t"></h4><div data-th="g_s4"></div></div>
    <div class="step glass"><h4 data-t="g_s5_t"></h4><div data-th="g_s5"></div></div>
  </div>
</section>

<!-- ============================================================ diagnostics -->
<section class="tab" id="tab-diag">
  <div class="tab-head"><div class="txt"><h2 data-t="diag_title">Diagnostics &amp; output</h2><p data-t="diag_idle"></p></div>
    <button type="button" class="primary" id="btn-doctor" data-t="btn_doctor">Run diagnostics</button></div>
  <div class="card glass" id="out-card">
    <h3 id="out-title" data-t="output">Output</h3>
    <div class="empty" id="out-idle" data-t="diag_empty">Nothing yet.</div>
    <pre id="out" hidden></pre>
  </div>
</section>

<!-- ============================================================ activity -->
<section class="tab" id="tab-log">
  <div class="tab-head"><div class="txt"><h2 data-t="log_title">Activity log</h2><p data-t="log_hint"></p></div>
    <button type="button" id="btn-log" data-t="refresh">Refresh</button></div>
  <div class="card glass"><div class="log" id="log"><div class="empty" data-t="loading">Loading…</div></div></div>
</section>

<!-- ============================================================ settings -->
<section class="tab" id="tab-settings">
  <div class="tab-head"><div class="txt"><h2 data-t="tab_settings">Settings</h2><p data-t="set_d"></p></div></div>
  <div class="card glass">
    <h3 data-t="set_id">Server identity</h3>
    <p class="sec-d" data-t="set_id_d"></p>
    <div class="grid">
      <div>
        <label for="b-name" data-t="b_name">Server name</label>
        <input type="text" id="b-name" maxlength="32" placeholder="Turkey · Main">
        <div class="hint" data-t="b_name_h"></div>
      </div>
      <div>
        <label for="b-icon" data-t="b_icon">Icon</label>
        <input type="text" id="b-icon" maxlength="16" placeholder="🇹🇷">
        <div class="emojis" id="b-emojis"></div>
        <div class="hint" data-t="b_icon_h"></div>
      </div>
    </div>
    <label style="margin-top:20px" data-t="b_color">Accent colour</label>
    <div class="swatches" id="b-colors"></div>
    <div class="bprev">
      <img id="b-prev-fav" alt="">
      <span class="tt" id="b-prev-title"></span>
      <span class="srv" id="b-prev-srv"><span class="ic" id="b-prev-icon"></span><span class="nm" id="b-prev-name"></span></span>
    </div>
    <div class="row">
      <button type="button" class="primary" id="b-save" data-t="b_save">Save</button>
      <button type="button" class="link" id="b-revert" data-t="b_revert">Undo changes</button>
    </div>
  </div>

  <div class="card glass" id="up-card">
    <h3 data-t="up_title">Update</h3>
    <p class="sec-d" data-t="up_d"></p>
    <div class="cf-state" id="up-state"></div>
    <div id="up-news"></div>
    <div class="row">
      <button type="button" class="primary" id="up-check" data-t="up_check">Check for an update</button>
      <button type="button" id="up-go" data-t="up_go" hidden>Update now</button>
    </div>
  </div>

  <div class="card glass" id="cf-card">
    <h3 data-t="cf_title">Cloudflare DNS certificates</h3>
    <p class="sec-d" data-t="cf_d"></p>
    <div class="cf-state" id="cf-state"></div>
    <label for="cf-token" data-t="cf_token">API token</label>
    <input type="password" id="cf-token" class="ltr" autocomplete="off" spellcheck="false" placeholder="Cloudflare API token">
    <div class="hint" data-th="cf_token_h"></div>
    <div class="row">
      <button type="button" class="primary" id="cf-save" data-t="cf_save">Check and save</button>
      <button type="button" id="cf-module" data-t="cf_module" hidden>Add the module to Caddy</button>
      <button type="button" class="link" id="cf-clear" data-t="cf_clear" hidden>Remove token</button>
    </div>
  </div>
</section>

</main>
</div>

<dialog id="raw">
  <div class="h2row">
    <h3 id="raw-title" class="ltr" style="font-size:16px;text-transform:none;letter-spacing:0;color:var(--ink)">Config</h3><span class="grow"></span>
    <button type="button" class="link" id="raw-close" data-t="close">Close</button>
  </div>
  <textarea id="raw-text" spellcheck="false" autocomplete="off"></textarea>
  <div class="hint" style="margin:10px 0 14px" data-th="raw_hint"></div>
  <pre id="raw-out" hidden style="margin-bottom:14px;max-height:220px"></pre>
  <div style="display:flex;gap:10px;align-items:center">
    <button type="button" class="primary" id="raw-save" data-t="raw_save">Save &amp; reload</button>
    <button type="button" class="link" id="raw-cancel" data-t="cancel">Cancel</button>
  </div>
</dialog>

<!-- shown once after an update: what this version changed -->
<dialog id="news-dlg">
  <h3 id="news-title" style="font-size:16px;text-transform:none;letter-spacing:0;color:var(--ink);margin-bottom:6px"></h3>
  <div id="news-body"></div>
  <div style="margin-top:18px"><button type="button" class="primary" id="news-ok" data-t="news_ok">Got it</button></div>
</dialog>

<!-- the site form moves in here while a site is edited -->
<dialog id="edit-dlg">
  <div class="h2row" style="margin-bottom:14px">
    <h3 id="edit-title" style="font-size:16px;text-transform:none;letter-spacing:0;color:var(--ink)">Edit</h3><span class="grow"></span>
    <button type="button" class="link" id="edit-close" data-t="close">Close</button>
  </div>
</dialog>

<script>
const $ = s => document.querySelector(s);

// ---------------------------------------------------------------- identity
const BRAND_COLORS = {violet:['#8f80ff','#52c3ff'], blue:['#4f8bff','#3ee0ff'], green:['#2fd68f','#3ec9ff'],
                      orange:['#ff8a3d','#ffc94d'], pink:['#ff5fa2','#a77bff'], red:['#ff5468','#ff9d5c']};
let BRAND = Object.assign({name:'', icon:'', color:'violet'}, /*__BRAND__*/null || {});

function escXml(s){ return String(s).replace(/[&<>"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c])); }
// Favicon text: a flag becomes its two letters (Windows has no flag emoji),
// any other icon is used as is, else the name's initials, else "SM".
function favText(b){
  const cps = [...(b.icon || '')];
  if (cps.length === 2 && cps.every(c => { const n = c.codePointAt(0); return n >= 0x1F1E6 && n <= 0x1F1FF; }))
    return cps.map(c => String.fromCharCode(c.codePointAt(0) - 0x1F1E6 + 65)).join('');
  if (cps.length) return b.icon;
  const w = (b.name || '').trim().split(/\s+/).filter(Boolean);
  if (w.length) return (w.length > 1 ? [...w[0]][0] + [...w[1]][0] : [...w[0]].slice(0, 2).join('')).toUpperCase();
  return 'SM';
}
function favUrl(b){
  const c = BRAND_COLORS[b.color] || BRAND_COLORS.violet, txt = favText(b);
  const fs = /^[A-Z0-9]{1,2}$/.test(txt) ? 28 : ([...txt].length > 2 ? 22 : 36);
  const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">'
    + '<stop offset="0" stop-color="' + c[0] + '"/><stop offset="1" stop-color="' + c[1] + '"/></linearGradient></defs>'
    + '<rect width="64" height="64" rx="16" fill="url(#g)"/><text x="32" y="34" text-anchor="middle" dominant-baseline="middle" '
    + 'font-family="Segoe UI,Arial,sans-serif" font-weight="700" font-size="' + fs + '" fill="#fff">' + escXml(txt) + '</text></svg>';
  return 'data:image/svg+xml,' + encodeURIComponent(svg);
}
function brandTitle(b){ return (b.name ? (b.icon ? b.icon + ' ' : '') + b.name + ' · ' : '') + 'Smart Caddy'; }
function applyBrand(b){
  const c = BRAND_COLORS[b.color] || BRAND_COLORS.violet;
  document.documentElement.style.setProperty('--acc', c[0]);
  document.documentElement.style.setProperty('--acc-2', c[1]);
  $('#fav').href = favUrl(b);
  document.title = brandTitle(b);
  $('#srv').hidden = !(b.name || b.icon);
  $('#srv-icon').textContent = b.icon || '';
  $('#srv-icon').hidden = !b.icon;
  $('#srv-name').textContent = b.name || '';
}

// ---------------------------------------------------------------- language
const I18N = {
en: {
  checking:'checking', caddy_running:'Caddy running', caddy_down:'Caddy down', sign_out:'Sign out',
  loading:'Loading…', close:'Close', cancel:'Cancel', refresh:'Refresh', optional:'(optional)',
  tile_sites:'Sites', tile_certs:'Certificates', tile_exp:'Expiring < 21 days', tile_cf:'Unmanaged in Caddyfile',
  heads_up:'Heads up',
  front_text:'{0} owns ports 80 and 443 on this server and hands the domains it knows to Caddy on {1}. Add sites normally, without Behind Xray: they are served on loopback, and each new domain is added to the list of {0} for you (it restarts for a few seconds).',
  ports_text:'This machine already has {0} on the address Caddy uses. Caddy cannot share a port, so an ordinary site will fail with <code>address already in use</code>. Add sites with <b>Behind Xray</b> ticked: Caddy listens on a loopback port and you add one fallback row in x-ui.',
  sites:'Sites', th_domain:'Domain', th_backend:'Backend', th_notes:'Notes',
  no_sites:'No sites yet. Add one with the form.', no_sites_cf:'No sites yet. Add one with the form, or import the ones found in the Caddyfile.',
  edit:'Edit', config:'Config', remove:'Remove',
  tag_pending:'no cert yet', tag_internal:'self-signed', tag_xray:'cert on Xray', tag_none:'plain HTTP',
  tag_sni:'Xray config', tag_sni_nofb:'browsers get no answer',
  sni_cli:'Xray clients connect straight through', sni_brw:'In a browser: {0}', sni_ib:'x-ui inbound: {0}', sni_ib_h:'The x-ui inbound that port 443 hands this name to',
  sni_redir:'goes to {0}', sni_404:'empty page (404)', sni_app:'shows {0} on this server', sni_none:'no answer',
  sb_t:'This name belongs to an Xray config',
  sb_d:'Xray clients use it as it is - nothing to change for them. Choose only what someone sees who opens <b class="ltr">https://{0}</b> in a browser:',
  sb_redir:'Send them to another site', sb_app:'Show a site or app on this server (port)', sb_none:'Show nothing (empty page, 404)',
  sb_full:'Show the full form', sb_need_url:'Type the address to send visitors to', sb_need_app:'Type the port (or address) of the site on this server',
  d_save:'Put on port 443', d_pick:'Which x-ui inbound?',
  sni_edit_note:'Port 443 hands this name straight to Xray ({0}): Xray clients connect directly, and what you set below is what a browser sees.',
  d_site_kept:'This name already has a site ({0}) - it stays as it is, and it is what a browser sees. Saving only puts the inbound on 443.', d_choose:'Pick an inbound', d_need_dom:'Type the domain the clients use for this inbound',
  d_none:'This server has no x-ui inbound that can go on 443 (Reality, or VLESS / Trojan with TLS over TCP).',
  d_nofront:'Port 443 has no name router yet, so an inbound cannot share it with the sites. Turn on Caddy\'s SNI router in the Reality tab first.',
  d_reality_h:'Reality: a browser that opens this name sees the real site it imitates ({0}) - nothing to choose here.',
  d_tls_h:'TLS: the inbound answers only Xray clients - choose below what a browser sees on this name. The inbound\'s certificate must be for this domain; Caddy\'s certificate (Certificates tab) renews by itself.',
  d_already:'Already on 443 - saving again only brings everything back in line.',
  d_list_t:'Straight to Xray on port 443', d_list_d:'Names that port 443 hands to an x-ui inbound and that have no site of their own - mostly Reality.',
  d_brw_real:'In a browser: the real site {0}', d_brw_nosite:'In a browser: no answer (no site for this name)', d_brw_other:'In a browser: whatever that program answers',
  howto_direct:'<ol><li>For an x-ui inbound that clients reach <b>straight on port 443</b>, without a CDN (Cloudflare cloud <b>grey</b>): <b>Reality</b>, or <b>VLESS / Trojan with TLS</b> over TCP.</li><li>Pick the inbound below - nothing to type. Saving moves it to 127.0.0.1, gives its name a line in the router on 443 and points its share links at port 443.</li><li><b>TLS</b>: choose what a browser sees on that name (the inbound itself only answers Xray clients). <b>Reality</b>: browsers see the real site it imitates - nothing to choose.</li><li>Configs through Cloudflare (orange cloud: WebSocket, XHTTP, gRPC) are the previous choice, not this one.</li></ol>',
  sb_nofb:'The Xray inbound behind this name cannot send browsers back (only VLESS / Trojan over TCP + TLS can), so browsers get no answer whatever you choose here.',
  sni_fb_h:'The SNI router sends :443 for this name to Xray ({0}). What Xray does not take itself (a browser) falls back to Caddy on 127.0.0.1:{1}, so the backend above still answers.',
  sni_nofb_h:'The SNI router sends :443 for this name to Xray ({0}) and that inbound cannot fall back to Caddy (only VLESS / Trojan over TCP + TLS can) - only Xray clients get through.',
  tag_path:'path', tag_behind_xray:'behind Xray', tag_unbuffered:'unbuffered', tag_insecure:'insecure upstream',
  ov_certs:'Certificates by days left', ov_all:'See all', ov_svc:'Services and ports', ov_log:'Last changes', ov_log_all:'Full log',
  ov_none:'No certificates yet', ov_p443:'Port 443', ov_p80:'Port 80', ov_free:'free', ov_front:'In front of Caddy',
  ov_direct:'Straight to Xray on 443', ov_found:'found on this server', ov_nf:'not installed',
  th_auto:'Auto', th_dark:'Dark', th_light:'Light', th_auto_h:'Theme follows your system - click for dark', th_dark_h:'Dark theme - click for light', th_light_h:'Light theme - click for automatic',
  rw_tag:'will not connect', rw_note:'route does not fit its inbound',
  rw_sum:'These routes (section 2, Routes) will not connect to their x-ui inbound: {0}. Click one to see what is wrong and the button that fixes it.',
  rw_fix_reality:'Open the Reality page', rw_fix_reality_on443:'Delete this route',
  rw_reality_on443:'This inbound is Reality and already reaches clients straight on port 443 (SNI {3}) - that is how your configs connect. This route through Caddy is never used and cannot work (Caddy cannot open Reality); delete it, the configs keep working. The path itself ({1}) is not the problem: it belongs to XHTTP, not to Caddy - XHTTP sends its data as HTTP requests inside the tunnel, to addresses like {1}/<session>/<piece>, and Xray uses them to put the pieces together and refuses a wrong path. Every XHTTP needs it, the same in x-ui and in the client; only this Caddy route is useless.',
  rw_deleted:'Route removed from the form - press Save to apply.',
  rw_this:'This route will not connect to that inbound:',
  rw_fix_tls_plain:'Fix: https:// + tick Admin panel', rw_fix_plain_https:'Fix: remove https://',
  rw_fix_verify:'Fix: tick Admin panel', rw_fix_need_h2c:'Fix: type XHTTP / gRPC',
  rw_fix_no_h2c:'Fix: type WebSocket / HTTPUpgrade', rw_fix_path:'Fix: use the path {0}',
  rw_fixed:'Changed in the form - press Save to apply.',
  rw_tls_plain:'The x-ui inbound has TLS, but Caddy talks plain HTTP to it (it answers 400). Either write the backend as https://{0} and tick "Admin panel" (= insecure upstream), or set Security to none in the inbound and give the links TLS in x-ui (External Proxy: Force TLS + SNI = this domain).',
  rw_plain_https:'The backend is https:// but the x-ui inbound has no TLS (the handshake fails, 502). Write it without https:// ({0}).',
  rw_verify:'The inbound has its own TLS: tick "Admin panel" (= insecure upstream), or Caddy rejects its certificate (502).',
  rw_need_h2c:'The inbound is XHTTP / gRPC: choose the type "XHTTP / gRPC" for this route.',
  rw_no_h2c:'The inbound is WebSocket / HTTPUpgrade: choose the type "WebSocket / HTTPUpgrade" for this route, not XHTTP / gRPC.',
  rw_path:'The inbound\'s path is {1}, this route is {2}: they must match.',
  rw_reality:'This inbound is Reality: Reality brings its own disguise and cannot sit behind Caddy. Two ways out: keep Reality and put the inbound on port 443 on the Reality page (then delete this route), or set Security to none in the x-ui inbound and keep this route - Caddy then gives it TLS with this domain\'s certificate. The path itself ({1}) is not the problem: it belongs to XHTTP, not to Caddy - XHTTP sends its data as HTTP requests inside the tunnel, to addresses like {1}/<session>/<piece>, and Xray uses them to put the pieces together and refuses a wrong path. Every XHTTP needs it, the same in x-ui and in the client.',
  tag_custom:'custom config', tag_imported:'imported', routes_n:'{0} routes',
  cf_title:'Found in Caddyfile', import_all:'Import all', import:'Import', lines:'lines',
  cf_hint:'Sites written straight into the Caddyfile. Importing moves each block unchanged into its own file, so it is served exactly as before and becomes editable here.',
  'no domain name (port, IP, localhost or wildcard)':'no domain name (port, IP, localhost or wildcard)',
  'already managed in sites.d':'already managed here', 'shares a line with other config':'shares a line with other config',
  confirm_import:'Import {0}?\n\nThe block moves unchanged out of the Caddyfile into its own file. A backup of the Caddyfile is kept, and nothing changes if Caddy rejects it.',
  imported_n:'Imported {0} site(s)', import_failed:'Import failed - see the output',
  output:'Output',
  form_add:'Add a site', form_edit:'Edit {0}',
  f_domain:'Domain',
  f_name:'Name', f_name_h:'A label for you, shown above the domain in the list - e.g. main panel link, subscription, modem, camera.',
  name_ideas:'Main panel link|Subscription|Modem|Camera|Website|CDN config|DNS server',
  f_domain_h:'The address visitors type. Its A record must point at this server. Behind Cloudflare, keep the cloud <b>grey</b> until the certificate is issued, then turn it orange.',
  f_target:'Main backend',
  f_target_h:'Where requests go when no route below matches: <code>8088</code> a port on this server · <code>https://127.0.0.1:27389</code> an app that speaks HTTPS itself · <code>/var/www/site</code> serve files from a folder · <code>example.com</code> proxy another website · <code>redirect:https://x.com</code> send visitors elsewhere.',
  f_routes:'Routes', add_route:'+ Add route', route_path:'/dns-query/*', route_target:'8000',
  f_routes_h:'Send particular paths to a different backend; everything else goes to the main backend. A DNS server: <code>/dns-query/*</code> → <code>8000</code>. A hidden Xray config: <code>/my-secret-path*</code> → <code>3103</code>. <code>*</code> matches anything after it, and routes are checked before the main backend.',
  f_path:'Path prefix',
  f_path_h:'Only for apps that live under a secret path, like x-ui. It is recorded and used for the link in the list; nothing is blocked, because the app already answers 404 outside its path.',
  f_host:'Host header',
  f_host_h:'Overrides the Host header sent to the backend. Leave it empty for normal apps. Routers and modems usually need <code>127.0.0.1</code>. Do not use it on admin panels: it breaks their live-stats websocket.',
  c_panel:'Admin panel',
  c_panel_h:'For x-ui, 3x-ui, Marzban, Hiddify and similar. Accepts the backend\'s self-signed certificate and turns off response buffering, so live traffic and speed numbers update.',
  c_notls:'Plain HTTP',
  c_notls_h:'Serve over http:// only, with no certificate. For testing, or when something in front already handles HTTPS.',
  c_xray:'Behind Xray',
  c_xray_h:'Use when Xray owns port 443 on this server. Caddy listens on a private loopback port and Xray forwards this domain to it; you add one fallback row in x-ui (shown after saving). The certificate then lives on the Xray inbound.',
  f_cert:'SSL certificate',
  cert_caddy:'Caddy - issues and renews it automatically (recommended)',
  cert_certbot:'Existing certbot certificate', cert_internal:'Self-signed (testing only)',
  f_cert_h:'Who provides the HTTPS certificate. Caddy gets one from Let\'s Encrypt the moment the site is saved and renews it on its own, with nothing else to run. Use certbot only if certbot can still renew it here - it needs port 80 free or nginx, which no longer holds once Caddy runs the server. Self-signed makes browsers warn.',
  cert_by_caddy:'SSL by Caddy', to_caddy:'Let Caddy manage SSL',
  confirm_to_caddy:'Hand {0}\'s certificate over to Caddy?\n\nCaddy gets a fresh certificate from Let\'s Encrypt and renews it by itself from now on. The site stays up meanwhile; the old certbot files are left untouched.',
  to_caddy_done:'Caddy now manages SSL for {0}',
  days_left:'{0} days left', renew:'Renew',
  confirm_renew:'Get a fresh certificate for {0} now?\n\nCaddy already renews it by itself about 30 days before it expires, so this is only needed if something is wrong. Caddy restarts for about a second; if no new certificate arrives the current one is put back.\n\nLet\'s Encrypt allows only 5 renewals of the same name per week.',
  renew_started:'Renewing {0}… Caddy restarts for a moment. The result shows up in the activity log within a minute.',
  btn_add:'Add site', btn_save:'Save changes', btn_doctor:'Run diagnostics', working:'Working…',
  note_imported:'This site was imported or edited by hand. Saving from the form rewrites it in the standard layout and drops its comments. The previous version stays in the activity log, and <b>Config</b> always edits the raw text.',
  toast_live:'{0} is live', toast_updated:'{0} updated', toast_failed:'Failed - see the output',
  confirm_remove:'Stop serving {0}?\n\nIts certificate is kept, so adding it back later is instant.',
  removed:'{0} removed', remove_failed:'Could not remove {0}',
  raw_hint:'Saved through <code>smart-caddy put</code>: Caddy validates it first and everything rolls back if it is rejected, so a typo cannot take the server down.',
  raw_save:'Save & reload', raw_saved:'{0} saved', raw_rejected:'Rejected - nothing changed, see the output', raw_read_fail:'Could not read the config',
  log_title:'Activity log', log_hint:'Every change, from the panel or the command line: who made it, what it printed, and exactly which lines of config changed.',
  log_empty:'No changes recorded yet.', log_changes:'Changes', log_output:'Output', log_nodiff:'No config files changed.',
  src_panel:'panel', src_cli:'terminal', failed:'failed',
  diag:'Diagnostics', running:'Running…', no_output:'(no output)',
  diag_title:'Diagnostics & output', diag_idle:'Run diagnostics to check the whole setup: ports, permissions, certificates, DNS and Xray fallbacks. The output of every action you take also shows up here.',
  dup_tag:'defined twice', dup_keep:'Keep this one',
  confirm_dup:'{0} is defined both here in the Caddyfile and in Smart Caddy.\n\nKeep the Caddyfile block: it replaces the managed copy and leaves the Caddyfile. The replaced copy stays in the activity log, and nothing changes if Caddy rejects it.',
  act_add:'Added', act_add_r:'Edited', act_del:'Removed', act_import:'Imported', act_put:'Config saved',
  act_fixbind:'Fixed bind', act_repair:'Repaired', act_uninstall:'Uninstalled', act_del_cert:'Certificate deleted',
  act_renew:'Certificate renewed', act_cert:'SSL handed to Caddy',
  tagline:'Reverse proxy control panel',
  tab_settings:'Settings',
  nav_pin:'Pin menu', nav_unpin:'Unpin menu', nav_menu:'Menu',
  set_d:'Settings for this panel. They are stored on this server and survive updates.',
  set_id:'Server identity',
  set_id_d:'Give this server a name, an icon and a colour. They appear in the browser tab, the favicon, the header and the sign-in page, so when you run Smart Caddy on several servers you always know which one is open.',
  b_name:'Server name', b_name_h:'Short and clear, e.g. Turkey, Iran - main, Germany 2. Up to 32 characters; Persian works too.',
  b_icon:'Icon', b_icon_h:'One emoji or a flag. A flag shows as its two letters in the favicon (TR, IR), because Windows has no flag emoji.',
  b_color:'Accent colour', b_save:'Save', b_saved:'Server identity saved', b_revert:'Undo changes', b_noname:'No name yet',
  tab_overview:'Overview', tab_sites:'Sites', tab_add:'Add site', tab_edit:'Edit site', tab_caddyfile:'Import',
  tab_guide:'Cloudflare CDN', tab_diag:'Diagnostics', tab_log:'Activity', tab_certs:'Certificates',
  tab_certs_d:'Where the certificate and key of every site sit on this server. Copy a path into x-ui, Xray or any program that serves TLS itself on the same domain.',
  certs_note:'Caddy renews these files <b>in place</b>, so a program that points at these paths always reads a fresh certificate - nothing to copy after a renewal. Xray re-reads its certificate files by itself; programs that load them only at start need a restart once in a while.<br><b>Where to use them:</b> on inbounds that do TLS themselves (TCP + TLS, Hysteria, Trojan). An x-ui <b>panel or subscription behind Caddy</b> must have its certificate fields <b>empty</b> - Caddy already does TLS, and a second TLS layer gives 502 / a broken sub link (<code>smart-caddy xui fix</code> clears them).',
  certs_none:'No certificates on this server yet.', certs_pending:'Caddy has not got a certificate for this domain yet. If ports 80/443 do not reach Caddy for it, switch it to Cloudflare DNS below.',
  cert_file:'Certificate', key_file:'Key', copy:'Copy', copied:'Copied',
  cert_cf:'Caddy - through Cloudflare DNS (no :80/:443 needed)',
  via_http:'HTTP check', via_cf:'Cloudflare DNS', use_cf:'Use Cloudflare DNS', use_http:'Use the HTTP check',
  certs_pending_cf:'Caddy is getting the certificate through Cloudflare DNS - this can take a few minutes.',
  certs_pending_nocf:'Caddy has not got a certificate for this domain yet. The domain must point to this server and reach Caddy on ports 80/443. If something else answers there for it (a front proxy, Xray), set a Cloudflare token in Settings - Caddy then gets it through DNS.',
  confirm_use_cf:'Get and renew the certificate of {0} through Cloudflare DNS from now on?\n\nPorts 80/443 no longer have to reach Caddy for it. The current certificate stays until it is renewed.',
  confirm_use_http:'Go back to the normal HTTP check for {0}?\n\nLet\'s Encrypt must then reach Caddy on port 80 or 443 for every renewal.',
  cf_title:'Cloudflare DNS certificates',
  cf_d:'For domains Let\'s Encrypt cannot reach on ports 80/443 - a front proxy sending the name to Xray, a firewall, a CDN-only setup. With a Cloudflare API token Caddy proves the domain with a DNS record instead. Choose it per site in the form, or switch a site on the Certificates page; when the normal HTTP check fails, Smart Caddy also switches to it by itself.',
  cf_token:'API token', cf_save:'Check and save', cf_module:'Add the module to Caddy', cf_clear:'Remove token',
  cf_token_h:'Cloudflare -> My Profile -> API Tokens -> Create Token -> template <b>Edit zone DNS</b>, zones: the domains you need. Stored on this server only, readable by root alone; never shown again.',
  cf_has_token:'token saved {0}', cf_no_token:'no token yet', cf_ok_token:'token {0} works', cf_bad_token:'Cloudflare refuses token {0} - make a new one', cf_tag_bad:'Cloudflare token refused', cf_note_go:'Open Settings', cf_bad_note:'Cloudflare refuses the API token saved on this server (deleted or expired), so certificates that go through Cloudflare DNS cannot renew: {0}. Make a new token in Cloudflare (DNS - Edit and Zone - Read) and save it in Settings, Cloudflare DNS certificates. Caddy then renews on its own.', cf_has_module:'Caddy has the Cloudflare module', cf_no_module:'Caddy has no Cloudflare module yet',
  cf_saved:'Token works and is saved. Zones it can edit: {0}\n\nCaddy restarts once to load it. If Caddy has no Cloudflare module yet, add it with the button below the token.',
  confirm_cf_module:'Add the Cloudflare DNS module to Caddy?\n\nThe server downloads a Caddy build with the module (from caddyserver.com, or the ready-made Smart-Caddy build on GitHub, ~50 MB), keeps the old one as a backup and restarts Caddy - sites are down for a second. The caddy package is held so apt does not undo it.',
  cf_module_started:'Adding the module - this takes up to two minutes. Caddy restarts at the end; the result appears in the activity log, and this page updates by itself.',
  confirm_cf_clear:'Remove the Cloudflare token from this server?', done_ok:'Done',
  tab_overview_d:'The state of Caddy, your sites and their certificates at a glance. This page refreshes by itself every 20 seconds.',
  tab_sites_d:'Every domain Caddy serves on this server. Pick one to see it and edit it beside the list; Config opens the raw Caddyfile text, which Caddy checks before anything is applied.',
  tab_add_d:'Three steps: pick the site type, type its domain and backend, then check the certificate. Only the domain and the main backend are required.',
  tile_sites_s:'domains served', tile_certs_s:'valid HTTPS certificates', tile_exp_s:'Caddy renews them by itself', tile_cf_s:'blocks you can import',
  qa_add:'Add a site', qa_add_d:'Point a domain at an app, a panel, a folder or another website.',
  qa_cdn:'Hide a config behind Cloudflare', qa_cdn_d:'Send XHTTP, gRPC, WebSocket or HTTPUpgrade through the orange cloud, so only Cloudflare\'s IP is visible.',
  qa_doctor:'Run a full check', qa_doctor_d:'Ports, permissions, certificates, DNS and Xray fallbacks in one go.',
  sec_basic:'Address and backend', sec_basic_d:'Which domain visitors open, and where Caddy sends them.',
  sec_opts:'Certificate and options', sec_opts_d:'The defaults suit almost every site. Change them only when you know you need to.',
  sec_mode:'Site type', sec_mode_d:'Tick what describes this site. Leave all three empty for an ordinary website or app.',
  routes_none:'No routes - every request goes to the main backend.',
  rt_http:'HTTP / WS / HTTPUpgrade', rt_h2c:'XHTTP / gRPC (h2c)',
  what_t:'What are you putting online?',
  k_web:'Website or app', k_panel:'x-ui / 3x-ui panel', k_inbound:'Xray config through CDN', k_direct:'Xray config directly on 443',
  k_web_d:'A port, a folder or another site on one domain', k_panel_d:'Panel port, path and sub read from x-ui itself',
  k_inbound_d:'A hidden path to a WS / XHTTP inbound behind Cloudflare', k_direct_d:'Caddy hands the name straight to an x-ui inbound (Reality / TLS)',
  st_1:'Site type', st_2:'Domain and backend', st_3:'Certificate and options', st_next:'Next', st_back:'Back',
  as_t:'What a browser gets', as_kind:'Kind', as_domain:'Domain', as_target:'Backend', as_path:'Path', as_routes:'Routes', as_cert:'Certificate',
  as_type:'Type', as_ib:'Inbound', as_brw:'A browser that opens this address gets {0}',
  as_brw_none:'Type a domain and a backend to see what a browser gets', as_plain:'none, plain HTTP', as_xray:'held by Xray', as_web:'normal site',
  sd_search:'Search', sd_all:'All', sd_warn:'Warnings', sd_cdn:'CDN', sd_panel:'Panels', sd_off:'Disabled', sd_none:'No site matches',
  sd_pick:'Pick a site on the list to see it and edit it here', sd_routes:'{0} routes', sd_route1:'1 route', sd_rw:'a route does not fit its inbound',
  howto_t:'How to fill this in',
  howto_web:'<ol><li><b>Domain</b>: the address visitors open, e.g. <code>app.example.com</code>. Its A record points at this server.</li><li><b>Main backend</b>: the app\'s port on this server, e.g. <code>8088</code> - or a folder (<code>/var/www/site</code>), another site (<code>example.com</code>) or <code>redirect:https://x.com</code>.</li><li><b>Routes</b> only when one path has to go somewhere else, e.g. <code>/dns-query/</code> → <code>8000</code>.</li><li>Save. Caddy gets the certificate by itself.</li></ol>',
  howto_panel:'<ol><li><b>Easiest</b>: put in the domain and press <b>Fill in from x-ui on this server</b> above - port, base path and subscription are filled in for you. The steps below are what it does.</li><li><b>In x-ui first</b> (Panel Settings): Listen IP <code>127.0.0.1</code>, and leave the panel\'s certificate and key fields <b>empty</b> - Caddy does HTTPS. The same on the Subscription tab.</li><li><b>Domain</b>: the panel\'s address, e.g. <code>panel.example.com</code>.</li><li><b>Panel port</b>: just the number, e.g. <code>2053</code> - never a path. If x-ui still has its own certificate, write <code>https://127.0.0.1:2053</code>.</li><li><b>Panel base path</b> (next to the port): the panel\'s <i>Web Base Path</i>, e.g. <code>/5wSobQvUFuNy4zBUcc</code>.</li><li><b>Subscription</b>: add a route of type <b>Web / Sub</b>: path = x-ui\'s <i>Sub Path</i> (e.g. <code>/sub/</code>), backend = the sub port (e.g. <code>2096</code>). In x-ui set <i>Sub URI</i> to <code>https://panel.example.com/sub/</code>.</li><li><b>Admin panel</b> (section 4) is ticked for you. Save, then open <code>https://panel.example.com/&lt;base path&gt;/</code>.</li></ol>',
  howto_inbound:'<ol><li><b>In x-ui</b>: an inbound with transport <b>WebSocket</b>, <b>HTTPUpgrade</b>, <b>XHTTP</b> or <b>gRPC</b>; Listen IP <code>127.0.0.1</code>; Security <code>none</code> (Caddy does TLS); a long random path, e.g. <code>/k8Jq2xVt</code> (gRPC: a service name).</li><li><b>Domain</b>: the name clients connect to. In Cloudflare its cloud is orange (grey until the certificate is issued).</li><li><b>Main backend</b>: what an ordinary visitor sees, e.g. <code>redirect:https://github.com</code> or a website port.</li><li><b>Route</b>: path = the inbound\'s path, tick the inbound\'s transport, backend = the inbound\'s port. The <code>*</code> is added for you.</li><li>In the x-ui share link: address = the domain (or a clean Cloudflare IP), port <code>443</code>, TLS on, SNI and Host = the domain.</li></ol>',
  rk_web:'Web / Sub', rk_ws:'WebSocket / HTTPUpgrade', rk_h2c:'XHTTP / gRPC',
  rr_open:'Openable', rr_inb:'Inbound', rr_name:'Name (optional)',
  tag_off:'Disabled', act_disable:'Disable', act_enable:'Enable', rt_on:'Enabled', rt_off:'Disabled', toast_disabled:'Disabled', toast_enabled:'Enabled',
  rh_web:'A website, an API or the x-ui subscription: path e.g. <code>/sub/</code>, backend = its port, e.g. <code>2096</code>.',
  rh_ws:'Path = the inbound\'s path in x-ui (e.g. <code>/gaming</code>), backend = the inbound\'s port.',
  rh_h2c:'XHTTP: the inbound\'s path. gRPC: <code>/</code> + the service name. Backend = the inbound\'s port; Caddy streams it unbuffered.',
  route_auto:'Enter the path as it is in x-ui or the app - the leading <code>/</code> and the trailing <code>*</code> (everything under it) are added automatically.',
  sec_extra:'Extra Caddy lines',
  f_aliases:'Other names for this site', f_aliases_h:'Names that show the same site, e.g. <code>www.example.com</code>. Comma or space between them. Each one gets its own certificate.',
  c_noenc:'No compression', c_noenc_h:'Send pages exactly as they are, not zipped. Only for checkers that read the raw HTML, such as the Enamad check.',
  f_blocks:'Other blocks in this file', f_blocks_h:'Caddy blocks outside the site itself, kept exactly as written - for example the site\'s own <code>http://</code> block that serves one check file on plain HTTP. If one of them is this site\'s <code>http://</code> block, no automatic redirect block is written next to it.',
  sec_extra_d:'Advanced and usually empty. These lines go into the site exactly as written, e.g. <code>header -Server</code> or an <code>import</code>. When a site already has lines like that, they show up here and are kept when you save.',
  note_drop:'Saving from the form drops these parts, which it cannot show: {0}. To keep them, edit this site as code.',
  open_code:'Edit as code',
  tab_reality:'Reality', rl_sync:'Sync now',
  rl_d:'x-ui Reality configs on port 443 next to the sites - set up and kept in step by themselves.',
  rl_none:'No Reality inbound in x-ui on this server.', rl_noxui:'No x-ui on this server.',
  rl_nofront:'Reality on :443 needs a program on :443 that routes by name. Another program holds :443 here, so Reality stays on its own port.',
  rl_on:'on :443', rl_off:'not on :443', rl_wait:'waiting for sync', rl_public:'listens on all addresses',
  rl_port:'internal port', rl_links:'share links', rl_nolinks:'none - x-ui uses the sub address',
  rl_take:'Take off 443', rl_take_confirm:'Take inbound {0} off port 443? It goes back to its own port {1} on all addresses, its share links go back to that port, and Caddy answers this name to browsers itself again. x-ui restarts for a few seconds; clients update their subscription afterwards.',
  rl_put:'Put on :443', rl_confirm:'Move inbound {0} to 127.0.0.1 and serve it on :443? x-ui and DNSGuard restart for a few seconds; clients update their subscription afterwards.',
  rl_synced:'In step with x-ui.', rl_pending:'x-ui changed - the next automatic sync (within a minute) applies it, or press Sync now.',
  rl_sni_t:'Caddy\'s SNI router',
  rl_sni_d:'This server has no DNSGuard, and Caddy holds :443 itself. Turned on, Caddy routes :443 and :80 by name (the caddy-l4 module): a Reality SNI goes straight to its inbound, everything else to your sites as before. Caddy downloads the module once (~40 MB) and restarts for a few seconds.',
  rl_sni_on:'Turn it on', rl_sni_off:'Turn Caddy\'s SNI router off', rl_sni_working:'Working… Caddy restarts; this page updates by itself.',
  rl_sni_confirm:'Turn on Caddy\'s SNI router? Caddy restarts for a few seconds.',
  rl_sni_offconfirm:'Turn the router off? Reality configs on :443 stop working until they get their own port again.',
  rl_router_caddy:'Router: Caddy (caddy-l4).', rl_router_dnsguard:'Router: DNSGuard.',
  rl_how:'How it works',
  rl_how_d:'<ol><li>In x-ui make a Reality inbound with <b>Listen IP</b> <code>127.0.0.1</code>, any free port, and a <b>target / SNI</b> such as <code>www.cloudflare.com</code>.</li><li>Within a minute the router (DNSGuard or Caddy) sends that SNI on :443 straight to it, and its share link says port <code>443</code>.</li><li>Change the SNI or delete the inbound - this follows by itself. Each Reality needs its own SNI.</li><li>An inbound that listens on all addresses keeps its own port; <b>Put on :443</b> moves it.</li></ol>',
  up_title:'Update', up_d:'Installs the latest published Smart-Caddy on this server - no SSH needed. Sites stay up; the panel restarts for a few seconds.',
  up_check:'Check for an update', up_go:'Update now', up_checking:'Checking…',
  up_none:'Up to date: v{0} (build {1}).', up_avail:'A new build is available: v{0} → v{1} (build {2} → {3}).',
  up_confirm:'Update Smart-Caddy on this server now? The panel restarts for a few seconds.',
  up_started:'Updating… this page reloads by itself in a few seconds.',
  up_recent:'Recent changes', up_next:'In the new version', news_title:'New in v{0}', news_ok:'Got it',
  xui_fill:'Fill in from x-ui on this server', xui_fill_h:'Reads the panel port, base path and subscription from x-ui - nothing to type.',
  xui_none:'No x-ui found on this server (/etc/x-ui/x-ui.db).',
  xui_done:'Filled in from x-ui: panel on port <b>{0}</b>, base path <code>{1}</code>{2}. Check the domain and save.',
  xui_done_sub:', subscription <code>{0}</code> → port <b>{1}</b>',
  xui_uri:'In x-ui → Settings → Subscription, set <b>Sub URI</b> to <code>{0}</code> (now: <code>{1}</code>) - otherwise the links x-ui hands out point to the wrong place.',
  xui_listen:'Tip: in x-ui set <b>Listen IP</b> to <code>127.0.0.1</code> for the panel and the subscription, so they are reachable only through this domain.',
  t_panel:'Panel port', t_inbound:'What an ordinary visitor sees',
  p_panel:'Panel base path (Web Base Path)',
  err_panel_path:'The main backend of a panel is its port, e.g. 2053 - a path like {0} goes in the base path field. It was moved there; enter the port.',
  f_routes_types:'Route type: <b>HTTP / WS / HTTPUpgrade</b> for websites, WebSocket and HTTPUpgrade inbounds · <b>XHTTP / gRPC (h2c)</b> for Xray XHTTP and gRPC inbounds - Caddy talks cleartext HTTP/2 to them and streams without buffering. The inbound itself listens on <code>127.0.0.1</code> with security <code>none</code>; Caddy does the TLS.',
  diag_empty:'Nothing yet. Run diagnostics, or take an action anywhere in the panel - its output lands here.',
  g_title:'Hide your server behind Cloudflare',
  g_intro:'Put Caddy between Cloudflare and an Xray inbound. Clients connect to Cloudflare, so a ping of the domain returns Cloudflare\'s IP while the traffic still leaves from this server. One domain can carry several configs, each on its own secret path.',
  g_which:'Which configs can go through Cloudflare', g_th_type:'Transport', g_th_cdn:'Through CDN', g_th_route:'Route type here', g_th_note:'Notes',
  g_yes:'Yes', g_no:'No',
  g_n_xhttp:'Mode <code>packet-up</code> works everywhere. <code>auto</code> / <code>stream-up</code> also need gRPC switched on in Cloudflare.',
  g_n_grpc:'Switch on <b>Network → gRPC</b> in Cloudflare. Route path: <code>/serviceName/*</code>.',
  g_n_ws:'Works out of the box. Client ALPN <code>http/1.1</code>.',
  g_n_hu:'Same as WebSocket. Client ALPN <code>http/1.1</code>.',
  g_n_no:'Cloudflare only carries HTTP. These need a direct connection to the server.',
  g_s1_t:'Prepare the inbound in x-ui',
  g_s1:'<ul><li><b>Listen</b>: <code>127.0.0.1</code> and any free port, e.g. <code>3103</code></li><li><b>Security</b>: <code>none</code> - TLS ends at Caddy. An inbound that keeps its own TLS puts <code>pinnedPeerCertSha256</code> into the share link, and behind Cloudflare that pin never matches</li><li><b>Path</b>: a long random path, e.g. <code>/k8Jq2xVt</code></li><li><b>Host</b>: your CDN domain, e.g. <code>cdn.example.com</code></li></ul>',
  g_s2_t:'Add the site here',
  g_s2:'<ul><li><b>Domain</b>: <code>cdn.example.com</code> (cloud still grey)</li><li><b>Main backend</b>: a cover site such as <code>redirect:https://www.google.com</code>, so the bare domain looks ordinary</li><li><b>Route</b>: <code>/k8Jq2xVt*</code> → <code>3103</code>, with the route type from the table above</li><li>More configs: one more route each, on the same domain</li></ul>',
  g_s3_t:'Switch on Cloudflare',
  g_s3:'<ul><li>Wait until the site shows a certificate, then turn the cloud <b>orange</b></li><li><b>SSL/TLS</b> → <code>Full (strict)</code></li><li><b>Network</b> → gRPC <b>on</b> (gRPC and XHTTP stream modes), WebSockets on</li><li>Keep <b>Always Use HTTPS</b> off, so Caddy can renew the certificate over port 80</li></ul>',
  g_s4_t:'The client link',
  g_s4:'<p>In x-ui → <b>Hosts</b> (or External Proxy) give the inbound an entry, so subscriptions come out right:</p><ul><li>Address <code>cdn.example.com</code> or a clean Cloudflare IP · port <code>443</code></li><li>Security <code>tls</code>, SNI and Host <code>cdn.example.com</code>, fingerprint <code>chrome</code></li><li>ALPN <code>h2,http/1.1</code> for XHTTP and gRPC, <code>http/1.1</code> for WebSocket and HTTPUpgrade</li></ul>',
  g_s5_t:'Check it',
  g_s5:'<ul><li><code>ping cdn.example.com</code> shows a Cloudflare IP</li><li>Connected through the config, a what-is-my-IP site shows this server\'s IP</li><li><code>curl -I https://cdn.example.com/k8Jq2xVt</code> answers <code>400</code> or <code>404</code> with <code>server: cloudflare</code> - that answer comes from Xray, so the path works. <code>502</code> means the inbound is not listening</li></ul>'
},
fa: {
  checking:'در حال بررسی', caddy_running:'Caddy فعال است', caddy_down:'Caddy خاموش است', sign_out:'خروج',
  loading:'در حال بارگذاری…', close:'بستن', cancel:'انصراف', refresh:'به‌روزرسانی', optional:'(اختیاری)',
  tile_sites:'سایت‌ها', tile_certs:'گواهی‌ها', tile_exp:'انقضا کمتر از ۲۱ روز', tile_cf:'مدیریت‌نشده در Caddyfile',
  heads_up:'توجه',
  front_text:'روی این سرور {0} پورت‌های 80 و 443 را دارد و دامنه‌هایی را که می‌شناسد روی {1} به Caddy تحویل می‌دهد. سایت‌ها را معمولی و بدون تیک «پشت Xray» اضافه کنید: روی loopback سرو می‌شوند و هر دامنهٔ جدید خودکار به فهرست {0} اضافه می‌شود ({0} چند ثانیه ری‌استارت می‌شود).',
  ports_text:'روی آدرسی که Caddy استفاده می‌کند، {0} از قبل پورت را گرفته است. Caddy نمی‌تواند پورت را با برنامهٔ دیگری شریک شود، پس سایت معمولی با خطای <code>address already in use</code> بالا نمی‌آید. سایت‌ها را با تیک <b>پشت Xray</b> اضافه کنید: Caddy روی یک پورت داخلی گوش می‌دهد و شما یک ردیف fallback در x-ui اضافه می‌کنید.',
  sites:'سایت‌ها', th_domain:'دامنه', th_backend:'مقصد', th_notes:'توضیحات',
  no_sites:'هنوز سایتی نیست. از فرم یکی اضافه کنید.', no_sites_cf:'هنوز سایتی نیست. از فرم یکی اضافه کنید یا سایت‌های پیداشده در Caddyfile را وارد کنید.',
  edit:'ویرایش', config:'کانفیگ', remove:'حذف',
  tag_pending:'هنوز گواهی ندارد', tag_internal:'خودامضا', tag_xray:'گواهی روی Xray', tag_none:'HTTP ساده',
  tag_sni:'کانفیگ Xray', tag_sni_nofb:'مرورگر جوابی نمی‌گیرد',
  sni_cli:'کلاینت‌های Xray مستقیم وصل می‌شوند', sni_brw:'در مرورگر: {0}', sni_ib:'اینباند x-ui: {0}', sni_ib_h:'اینباند x-ui که پورت 443 این اسم را به آن می‌دهد',
  sni_redir:'می‌رود به {0}', sni_404:'صفحهٔ خالی (404)', sni_app:'{0} روی همین سرور را نشان می‌دهد', sni_none:'جوابی نمی‌گیرد',
  sb_t:'این دامنه مال یک کانفیگ Xray است',
  sb_d:'کلاینت‌های Xray همین‌طور از آن استفاده می‌کنند و برای آن‌ها چیزی لازم نیست عوض شود. فقط انتخاب کنید کسی که <b class="ltr">https://{0}</b> را در مرورگر باز می‌کند چه ببیند:',
  sb_redir:'فرستادن به یک سایت دیگر', sb_app:'نشان دادن یک سایت یا برنامه روی همین سرور (پورت)', sb_none:'هیچ‌چیز (صفحهٔ خالی، 404)',
  sb_full:'نمایش فرم کامل', sb_need_url:'آدرس سایتی را که بازدیدکننده به آن برود بنویسید', sb_need_app:'پورت (یا آدرس) سایت روی همین سرور را بنویسید',
  d_save:'بردن روی پورت 443', d_pick:'کدام اینباند x-ui؟',
  sni_edit_note:'پورت 443 این اسم را مستقیم به Xray می‌دهد ({0}): کلاینت‌های Xray مستقیم وصل می‌شوند و چیزی که پایین تنظیم می‌کنید همان است که مرورگر می‌بیند.',
  d_site_kept:'این اسم از قبل سایت دارد ({0}) - همان‌طور می‌ماند و مرورگر همان را می‌بیند. ذخیره فقط اینباند را روی 443 می‌برد.', d_choose:'یک اینباند انتخاب کنید', d_need_dom:'دامنه‌ای را که کلاینت‌ها برای این اینباند استفاده می‌کنند بنویسید',
  d_none:'روی این سرور اینباندی از x-ui نیست که بشود روی 443 برد (Reality، یا VLESS / Trojan با TLS روی TCP).',
  d_nofront:'پورت 443 هنوز مسیریاب اسم ندارد، پس اینباند نمی‌تواند آن را با سایت‌ها شریک شود. اول در تب Reality مسیریاب SNI خود Caddy را روشن کنید.',
  d_reality_h:'Reality: مرورگری که این اسم را باز کند همان سایت واقعی‌ای را می‌بیند که Reality از آن تقلید می‌کند ({0}) - اینجا چیزی برای انتخاب نیست.',
  d_tls_h:'TLS: این اینباند فقط به کلاینت‌های Xray جواب می‌دهد - پایین انتخاب کنید مرورگر روی این اسم چه ببیند. گواهی اینباند باید برای همین دامنه باشد؛ گواهی Caddy (تب گواهی‌ها) خودش تمدید می‌شود.',
  d_already:'از قبل روی 443 است - ذخیرهٔ دوباره فقط همه‌چیز را دوباره هماهنگ می‌کند.',
  d_list_t:'مستقیم به Xray روی پورت 443', d_list_d:'اسم‌هایی که پورت 443 آن‌ها را به یک اینباند x-ui می‌دهد و سایت جداگانه ندارند - بیشترشان Reality.',
  d_brw_real:'در مرورگر: سایت واقعی {0}', d_brw_nosite:'در مرورگر: جوابی نمی‌گیرد (این اسم سایت ندارد)', d_brw_other:'در مرورگر: هرچه آن برنامه جواب بدهد',
  howto_direct:'<ol><li>برای اینباندی از x-ui که کلاینت‌ها <b>مستقیم روی پورت 443</b> به آن وصل می‌شوند، بدون CDN (ابر Cloudflare <b>خاکستری</b>): <b>Reality</b>، یا <b>VLESS / Trojan با TLS</b> روی TCP.</li><li>اینباند را از لیست پایین انتخاب کنید - لازم نیست چیزی تایپ کنید. با ذخیره، اینباند روی 127.0.0.1 می‌رود، اسمش در مسیریاب 443 ثبت می‌شود و لینک‌هایش روی پورت 443 می‌روند.</li><li><b>TLS</b>: انتخاب کنید مرورگر روی آن اسم چه ببیند (خود اینباند فقط به کلاینت‌های Xray جواب می‌دهد). <b>Reality</b>: مرورگر سایت واقعی‌ای را می‌بیند که از آن تقلید می‌کند - چیزی برای انتخاب نیست.</li><li>کانفیگ‌هایی که از Cloudflare رد می‌شوند (ابر نارنجی: WebSocket، XHTTP، gRPC) گزینهٔ قبلی هستند، نه این.</li></ol>',
  sb_nofb:'اینباند Xray پشت این دامنه نمی‌تواند مرورگر را برگرداند (فقط VLESS / Trojan روی TCP + TLS می‌تواند)، پس هرچه اینجا انتخاب کنید مرورگر جوابی نمی‌گیرد.',
  sni_fb_h:'مسیریاب SNI ترافیک :443 این نام را به Xray ({0}) می‌دهد. هرچه Xray خودش برندارد (مثلاً مرورگر) از راه fallback به Caddy روی 127.0.0.1:{1} برمی‌گردد، پس همین بک‌اند جواب می‌دهد.',
  sni_nofb_h:'مسیریاب SNI ترافیک :443 این نام را به Xray ({0}) می‌دهد و آن اینباند نمی‌تواند به Caddy برگرداند (فقط VLESS / Trojan روی TCP + TLS می‌تواند) - فقط کلاینت‌های Xray وصل می‌شوند.',
  tag_path:'مسیر', tag_behind_xray:'پشت Xray', tag_unbuffered:'بدون بافر', tag_insecure:'بک‌اند بدون بررسی گواهی',
  ov_certs:'گواهی‌ها به ترتیب روزهای مانده', ov_all:'همه', ov_svc:'سرویس‌ها و پورت‌ها', ov_log:'آخرین تغییرات', ov_log_all:'گزارش کامل',
  ov_none:'هنوز گواهی‌ای نیست', ov_p443:'پورت 443', ov_p80:'پورت 80', ov_free:'آزاد', ov_front:'جلوی Caddy',
  ov_direct:'مستقیم به Xray روی 443', ov_found:'روی این سرور هست', ov_nf:'نصب نیست',
  th_auto:'خودکار', th_dark:'تیره', th_light:'روشن', th_auto_h:'تم مثل سیستم شماست - برای تیره کلیک کنید', th_dark_h:'تم تیره - برای روشن کلیک کنید', th_light_h:'تم روشن - برای خودکار کلیک کنید',
  rw_tag:'وصل نمی‌شود', rw_note:'مسیر با اینباندش جور نیست',
  rw_sum:'این مسیرها (بخش ۲، مسیرها) به اینباند x-ui خودشان وصل نمی‌شوند: {0}. روی هر کدام بزنید تا ببینید چه چیزی جور نیست و دکمهٔ درست کردنش کجاست.',
  rw_fix_reality:'برو به صفحهٔ ریالیتی', rw_fix_reality_on443:'این مسیر را پاک کن',
  rw_reality_on443:'این اینباند Reality است و همین الان مستقیم روی پورت 443 به کلاینت‌ها می‌رسد (SNI {3}) - کانفیگ‌های شما از همین راه وصل می‌شوند. این مسیر از طریق Caddy هیچ‌وقت استفاده نمی‌شود و کار هم نمی‌کند (Caddy نمی‌تواند Reality را باز کند)؛ پاکش کنید، کانفیگ‌ها کار می‌کنند. خود path ({1}) مشکلی ندارد: مال پروتکل XHTTP است، نه Caddy - XHTTP داده را به شکل درخواست‌های HTTP داخل تونل می‌فرستد، با آدرس‌هایی مثل {1}/<جلسه>/<تکه>، و Xray با همین آدرس تکه‌ها را کنار هم می‌گذارد و path اشتباه را رد می‌کند. هر XHTTP آن را لازم دارد و باید در x-ui و کلاینت یکی باشد؛ فقط این مسیر Caddy بیهوده است.',
  rw_deleted:'مسیر از فرم برداشته شد - برای اعمال، ذخیره را بزنید.',
  rw_this:'این مسیر به آن اینباند وصل نمی‌شود:',
  rw_fix_tls_plain:'درست کن: <bdi dir=ltr>https://</bdi> + تیک پنل مدیریتی', rw_fix_plain_https:'درست کن: <bdi dir=ltr>https://</bdi> را بردار',
  rw_fix_verify:'درست کن: تیک پنل مدیریتی', rw_fix_need_h2c:'درست کن: نوع XHTTP / gRPC',
  rw_fix_no_h2c:'درست کن: نوع WebSocket / HTTPUpgrade', rw_fix_path:'درست کن: مسیر {0}',
  rw_fixed:'در فرم عوض شد - برای اعمال، ذخیره را بزنید.',
  rw_tls_plain:'اینباند x-ui روی TLS است، ولی Caddy با HTTP ساده به آن وصل می‌شود (جواب 400). یا بک‌اند را https://{0} بنویسید و تیک «پنل مدیریتی» (= بک‌اند بدون بررسی گواهی) را بزنید، یا Security اینباند را none کنید و TLS لینک‌ها را در x-ui بدهید (External Proxy: Force TLS و SNI = همین دامنه).',
  rw_plain_https:'بک‌اند https:// است ولی اینباند x-ui TLS ندارد (اتصال TLS شکست می‌خورد، 502). آن را بدون https:// بنویسید ({0}).',
  rw_verify:'اینباند TLS خودش را دارد: تیک «پنل مدیریتی» (= بک‌اند بدون بررسی گواهی) را بزنید، وگرنه Caddy گواهی آن را رد می‌کند (502).',
  rw_need_h2c:'اینباند XHTTP / gRPC است: نوع این مسیر را «XHTTP / gRPC» بگذارید.',
  rw_no_h2c:'اینباند WebSocket / HTTPUpgrade است: نوع این مسیر را «WebSocket / HTTPUpgrade» بگذارید، نه XHTTP / gRPC.',
  rw_path:'مسیر اینباند {1} است و این مسیر {2}: باید یکی باشند.',
  rw_reality:'این اینباند Reality است: Reality استتار خودش را دارد و پشت Caddy کار نمی‌کند. دو راه: Reality بماند و اینباند را در صفحهٔ ریالیتی روی پورت 443 بگذارید (بعد این مسیر را پاک کنید)، یا در x-ui، Security اینباند را none کنید و این مسیر بماند - آن‌وقت Caddy با گواهی همین دامنه به آن TLS می‌دهد. خود path ({1}) مشکلی ندارد: مال پروتکل XHTTP است، نه Caddy - XHTTP داده را به شکل درخواست‌های HTTP داخل تونل می‌فرستد، با آدرس‌هایی مثل {1}/<جلسه>/<تکه>، و Xray با همین آدرس تکه‌ها را کنار هم می‌گذارد و path اشتباه را رد می‌کند. هر XHTTP آن را لازم دارد و باید در x-ui و کلاینت یکی باشد.',
  tag_custom:'کانفیگ سفارشی', tag_imported:'واردشده', routes_n:'{0} مسیر',
  cf_title:'پیداشده در Caddyfile', import_all:'وارد کردن همه', import:'وارد کردن', lines:'خطوط',
  cf_hint:'سایت‌هایی که مستقیم داخل Caddyfile نوشته شده‌اند. وارد کردن، هر بلاک را بدون هیچ تغییری به فایل جداگانهٔ خودش منتقل می‌کند؛ سایت دقیقاً مثل قبل سرویس می‌دهد و از اینجا قابل ویرایش می‌شود.',
  'no domain name (port, IP, localhost or wildcard)':'نام دامنه ندارد (پورت، IP، localhost یا wildcard)',
  'already managed in sites.d':'از قبل اینجا مدیریت می‌شود', 'shares a line with other config':'با کانفیگ دیگری در یک خط است',
  confirm_import:'{0} وارد شود؟\n\nبلاک بدون تغییر از Caddyfile به فایل جداگانه منتقل می‌شود. از Caddyfile نسخهٔ پشتیبان گرفته می‌شود و اگر Caddy قبول نکند هیچ چیز تغییر نمی‌کند.',
  imported_n:'{0} سایت وارد شد', import_failed:'وارد کردن ناموفق بود - خروجی را ببینید',
  output:'خروجی',
  form_add:'افزودن سایت', form_edit:'ویرایش {0}',
  f_domain:'دامنه',
  f_name:'نام', f_name_h:'یک اسم برای خودتان که در لیست بالای دامنه نشان داده می‌شود؛ مثلاً لینک اصلی پنل، ساب، مودم، دوربین.',
  name_ideas:'لینک اصلی پنل|ساب|مودم|دوربین|سایت|کانفیگ CDN|سرور DNS',
  f_domain_h:'آدرسی که کاربر در مرورگر می‌زند. رکورد A آن باید به IP همین سرور اشاره کند. اگر پشت Cloudflare است، تا وقتی گواهی صادر نشده ابر را <b>خاکستری</b> نگه دارید و بعد نارنجی کنید.',
  f_target:'مقصد اصلی',
  f_target_h:'درخواست‌هایی که با هیچ‌کدام از مسیرهای پایین جور نیستند به اینجا می‌روند: <code>8088</code> یک پورت روی همین سرور · <code>https://127.0.0.1:27389</code> برنامه‌ای که خودش HTTPS دارد · <code>/var/www/site</code> نمایش فایل‌های یک پوشه · <code>example.com</code> پروکسی به یک سایت دیگر · <code>redirect:https://x.com</code> فرستادن بازدیدکننده به جای دیگر.',
  f_routes:'مسیرها', add_route:'+ افزودن مسیر', route_path:'/dns-query/*', route_target:'8000',
  f_routes_h:'مسیرهای مشخص را به مقصد دیگری بفرستید؛ بقیهٔ درخواست‌ها به مقصد اصلی می‌روند. سرور DNS: <code>/dns-query/*</code> ← <code>8000</code>. یک کانفیگ مخفی Xray: <code>/my-secret-path*</code> ← <code>3103</code>. <code>*</code> یعنی هر چیزی بعد از آن، و مسیرها قبل از مقصد اصلی بررسی می‌شوند.',
  f_path:'پیشوند مسیر',
  f_path_h:'فقط برای برنامه‌هایی که زیر یک مسیر مخفی هستند، مثل x-ui. ثبت می‌شود و برای لینک داخل لیست استفاده می‌شود؛ چیزی مسدود نمی‌شود، چون خود برنامه بیرون از مسیرش 404 می‌دهد.',
  f_host:'هدر Host',
  f_host_h:'هدر Host ارسالی به بک‌اند را عوض می‌کند. برای برنامه‌های معمولی خالی بگذارید. روترها و مودم‌ها معمولاً <code>127.0.0.1</code> می‌خواهند. روی پنل‌های مدیریتی استفاده نکنید؛ وب‌سوکت آمار زنده‌شان را خراب می‌کند.',
  c_panel:'پنل مدیریتی',
  c_panel_h:'برای x-ui، 3x-ui، مرزبان، هیدیفای و مشابه. گواهی خودامضای بک‌اند را قبول می‌کند و بافر پاسخ را خاموش می‌کند تا آمار زندهٔ ترافیک و سرعت به‌روز شود.',
  c_notls:'HTTP ساده',
  c_notls_h:'فقط با http:// و بدون هیچ گواهی سرویس می‌دهد. برای تست، یا وقتی چیز دیگری جلوتر HTTPS را انجام می‌دهد.',
  c_xray:'پشت Xray',
  c_xray_h:'وقتی Xray پورت 443 این سرور را گرفته است. Caddy روی یک پورت داخلی (loopback) گوش می‌دهد و Xray این دامنه را به آن می‌فرستد؛ شما یک ردیف fallback در x-ui اضافه می‌کنید (بعد از ذخیره نشان داده می‌شود). گواهی در این حالت روی inbound خود Xray است.',
  f_cert:'گواهی SSL',
  cert_caddy:'Caddy - خودکار می‌گیرد و تمدید می‌کند (پیشنهادی)',
  cert_certbot:'گواهی موجود certbot', cert_internal:'خودامضا (فقط برای تست)',
  f_cert_h:'چه کسی گواهی HTTPS را تهیه کند. Caddy همان لحظهٔ ذخیره از Let\'s Encrypt گواهی می‌گیرد و خودش تمدیدش می‌کند؛ لازم نیست کار دیگری انجام دهید. certbot را فقط وقتی انتخاب کنید که بتواند اینجا تمدید کند - به پورت 80 آزاد یا nginx نیاز دارد که وقتی Caddy سرور را می‌گرداند برقرار نیست. خودامضا باعث هشدار مرورگر می‌شود.',
  cert_by_caddy:'SSL توسط Caddy', to_caddy:'مدیریت SSL با Caddy',
  confirm_to_caddy:'گواهی {0} به Caddy سپرده شود؟\n\nCaddy یک گواهی تازه از Let\'s Encrypt می‌گیرد و از این به بعد خودش تمدیدش می‌کند. سایت در این مدت بالا می‌ماند و فایل‌های قبلی certbot دست‌نخورده می‌مانند.',
  to_caddy_done:'SSL دامنهٔ {0} حالا با Caddy است',
  days_left:'{0} روز مانده', renew:'تمدید',
  confirm_renew:'همین الان برای {0} گواهی تازه گرفته شود؟\n\nCaddy خودش حدود ۳۰ روز قبل از انقضا تمدید می‌کند، پس فقط وقتی مشکلی هست لازم است. Caddy حدود یک ثانیه ری‌استارت می‌شود و اگر گواهی جدید نرسد، گواهی فعلی برگردانده می‌شود.\n\nLet\'s Encrypt برای یک دامنه فقط ۵ بار تمدید در هفته اجازه می‌دهد.',
  renew_started:'در حال تمدید {0}… Caddy برای لحظه‌ای ری‌استارت می‌شود. نتیجه تا یک دقیقه دیگر در گزارش تغییرات می‌آید.',
  btn_add:'افزودن سایت', btn_save:'ذخیرهٔ تغییرات', btn_doctor:'اجرای عیب‌یابی', working:'در حال انجام…',
  note_imported:'این سایت وارد شده یا دستی ویرایش شده است. ذخیره از طریق فرم، آن را با چیدمان استاندارد بازنویسی می‌کند و توضیحات (کامنت‌ها) حذف می‌شوند. نسخهٔ قبلی در گزارش تغییرات می‌ماند و دکمهٔ <b>کانفیگ</b> همیشه متن خام را ویرایش می‌کند.',
  toast_live:'{0} فعال شد', toast_updated:'{0} به‌روز شد', toast_failed:'ناموفق بود - خروجی را ببینید',
  confirm_remove:'سرویس‌دهی {0} متوقف شود؟\n\nگواهی آن نگه داشته می‌شود تا اضافه کردن دوباره فوری باشد.',
  removed:'{0} حذف شد', remove_failed:'حذف {0} ناموفق بود',
  raw_hint:'از طریق <code>smart-caddy put</code> ذخیره می‌شود: Caddy اول آن را بررسی می‌کند و اگر رد شود همه چیز برمی‌گردد، پس یک اشتباه تایپی سرور را از کار نمی‌اندازد.',
  raw_save:'ذخیره و اعمال', raw_saved:'{0} ذخیره شد', raw_rejected:'رد شد - هیچ چیز تغییر نکرد، خروجی را ببینید', raw_read_fail:'خواندن کانفیگ ممکن نشد',
  log_title:'گزارش تغییرات', log_hint:'همهٔ تغییرات، چه از پنل چه از ترمینال: چه کسی انجام داد، چه خروجی‌ای داشت و دقیقاً کدام خطوط کانفیگ عوض شد.',
  log_empty:'هنوز تغییری ثبت نشده است.', log_changes:'تغییرات', log_output:'خروجی', log_nodiff:'هیچ فایل کانفیگی تغییر نکرد.',
  src_panel:'پنل', src_cli:'ترمینال', failed:'ناموفق',
  diag:'عیب‌یابی', running:'در حال اجرا…', no_output:'(بدون خروجی)',
  diag_title:'عیب‌یابی و خروجی', diag_idle:'با اجرای عیب‌یابی کل تنظیمات بررسی می‌شود: پورت‌ها، دسترسی فایل‌ها، گواهی‌ها، DNS و fallbackهای Xray. خروجی هر کاری که انجام می‌دهید هم اینجا نمایش داده می‌شود.',
  dup_tag:'دو بار تعریف شده', dup_keep:'همین را نگه دار',
  confirm_dup:'{0} هم اینجا در Caddyfile و هم در Smart Caddy تعریف شده است.\n\nبلاک Caddyfile نگه داشته شود: جای نسخهٔ مدیریت‌شده را می‌گیرد و از Caddyfile خارج می‌شود. نسخهٔ جایگزین‌شده در گزارش تغییرات می‌ماند و اگر Caddy قبول نکند هیچ چیز تغییر نمی‌کند.',
  act_add:'افزوده شد', act_add_r:'ویرایش شد', act_del:'حذف شد', act_import:'وارد شد', act_put:'کانفیگ ذخیره شد',
  act_fixbind:'اصلاح bind', act_repair:'تعمیر', act_uninstall:'حذف نصب', act_del_cert:'گواهی حذف شد',
  act_renew:'گواهی تمدید شد', act_cert:'SSL به Caddy سپرده شد',
  tagline:'پنل مدیریت ریورس پروکسی',
  tab_settings:'تنظیمات',
  nav_pin:'پین منو', nav_unpin:'برداشتن پین منو', nav_menu:'منو',
  set_d:'تنظیمات این پنل. روی همین سرور ذخیره می‌شوند و با آپدیت از بین نمی‌روند.',
  set_id:'هویت سرور',
  set_id_d:'برای این سرور یک نام، آیکون و رنگ انتخاب کنید. در تب مرورگر، آیکون سایت (favicon)، بالای پنل و صفحهٔ ورود نمایش داده می‌شوند تا وقتی Smart Caddy را روی چند سرور دارید، همیشه بدانید کدام باز است.',
  b_name:'نام سرور', b_name_h:'کوتاه و واضح، مثلاً ترکیه، ایران - اصلی، آلمان ۲. حداکثر ۳۲ کاراکتر؛ فارسی هم می‌شود.',
  b_icon:'آیکون', b_icon_h:'یک ایموجی یا پرچم. پرچم در favicon به‌صورت دو حرف نمایش داده می‌شود (TR، IR)، چون ویندوز ایموجی پرچم ندارد.',
  b_color:'رنگ', b_save:'ذخیره', b_saved:'هویت سرور ذخیره شد', b_revert:'لغو تغییرات', b_noname:'هنوز نامی ندارد',
  tab_overview:'داشبورد', tab_sites:'سایت‌ها', tab_add:'افزودن سایت', tab_edit:'ویرایش سایت', tab_caddyfile:'وارد کردن',
  tab_guide:'CDN کلودفلر', tab_diag:'عیب‌یابی', tab_log:'گزارش تغییرات', tab_certs:'گواهی‌ها',
  tab_certs_d:'محل فایل گواهی و کلید هر سایت روی این سرور. مسیر را کپی کنید و در x-ui، Xray یا هر برنامه‌ای که خودش TLS همان دامنه را سرو می‌کند بگذارید.',
  certs_note:'Caddy این فایل‌ها را <b>در همان مسیر</b> تمدید می‌کند؛ پس برنامه‌ای که به این مسیرها اشاره کند همیشه گواهی تازه را می‌خواند و بعد از تمدید کپی لازم نیست. Xray فایل گواهی را خودش دوباره می‌خواند؛ برنامه‌هایی که فقط هنگام شروع می‌خوانند، گاهی یک restart لازم دارند.<br><b>کجا استفاده شوند:</b> روی اینباندهایی که خودشان TLS دارند (TCP + TLS، Hysteria، Trojan). برای <b>پنل یا ساب x-ui که پشت Caddy است</b> فیلدهای گواهی در x-ui باید <b>خالی</b> بمانند - Caddy خودش TLS را انجام می‌دهد و TLS دوم باعث 502 یا خراب شدن لینک ساب می‌شود (<code>smart-caddy xui fix</code> آن‌ها را خالی می‌کند).',
  certs_none:'هنوز گواهی‌ای روی این سرور نیست.', certs_pending:'Caddy هنوز برای این دامنه گواهی نگرفته است. اگر پورت ۸۰/۴۴۳ برای این دامنه به Caddy نمی‌رسد، با دکمهٔ زیر آن را به DNS کلودفلر ببرید.',
  cert_file:'گواهی', key_file:'کلید', copy:'کپی', copied:'کپی شد',
  cert_cf:'Caddy - از راه DNS کلودفلر (پورت ۸۰/۴۴۳ لازم نیست)',
  via_http:'بررسی HTTP', via_cf:'DNS کلودفلر', use_cf:'استفاده از DNS کلودفلر', use_http:'بازگشت به بررسی HTTP',
  certs_pending_cf:'Caddy در حال گرفتن گواهی از راه DNS کلودفلر است - ممکن است چند دقیقه طول بکشد.',
  certs_pending_nocf:'Caddy هنوز برای این دامنه گواهی نگرفته است. دامنه باید به این سرور اشاره کند و از پورت ۸۰/۴۴۳ به Caddy برسد. اگر برنامهٔ دیگری آن‌جا جواب این دامنه را می‌دهد (پروکسی جلویی، Xray)، در «تنظیمات» توکن کلودفلر بگذارید تا Caddy گواهی را از راه DNS بگیرد.',
  confirm_use_cf:'گواهی {0} از این به بعد از راه DNS کلودفلر گرفته و تمدید شود؟\n\nدیگر لازم نیست پورت ۸۰/۴۴۳ برای این دامنه به Caddy برسد. گواهی فعلی تا تمدید بعدی می‌ماند.',
  confirm_use_http:'برای {0} به بررسی عادی HTTP برگردیم؟\n\nدر این صورت Let\'s Encrypt برای هر تمدید باید از پورت ۸۰ یا ۴۴۳ به Caddy برسد.',
  cf_title:'گواهی از راه DNS کلودفلر',
  cf_d:'برای دامنه‌هایی که Let\'s Encrypt از پورت ۸۰/۴۴۳ به آن‌ها نمی‌رسد - پروکسی جلویی که دامنه را به Xray می‌دهد، فایروال، یا فقط CDN. با توکن API کلودفلر، Caddy مالکیت دامنه را با یک رکورد DNS ثابت می‌کند. روش را برای هر سایت در فرم انتخاب کنید یا در صفحهٔ «گواهی‌ها» عوض کنید؛ اگر بررسی عادی HTTP شکست بخورد، Smart Caddy خودش هم به این روش می‌رود.',
  cf_token:'توکن API', cf_save:'بررسی و ذخیره', cf_module:'افزودن ماژول به Caddy', cf_clear:'حذف توکن',
  cf_token_h:'Cloudflare -> My Profile -> API Tokens -> Create Token -> قالب <b>Edit zone DNS</b> و دامنه‌های لازم. فقط روی همین سرور و فقط برای root ذخیره می‌شود و دیگر نمایش داده نمی‌شود.',
  cf_has_token:'توکن ذخیره شده {0}', cf_no_token:'هنوز توکنی نیست', cf_ok_token:'توکن {0} کار می‌کند', cf_bad_token:'کلودفلر توکن {0} را قبول نمی‌کند - یک توکن تازه بساز', cf_tag_bad:'توکن کلودفلر رد شد', cf_note_go:'باز کردن تنظیمات', cf_bad_note:'کلودفلر توکن API ذخیره‌شده روی این سرور را قبول نمی‌کند (پاک شده یا منقضی شده)، پس گواهی‌هایی که از راه DNS کلودفلر گرفته می‌شوند تمدید نمی‌شوند: {0}. در کلودفلر یک توکن تازه بساز (دسترسی ویرایش DNS و خواندن Zone) و در تنظیمات، بخش گواهی با DNS کلودفلر ذخیره کن. بعد Caddy خودش تمدید می‌کند.', cf_has_module:'Caddy ماژول کلودفلر را دارد', cf_no_module:'Caddy هنوز ماژول کلودفلر ندارد',
  cf_saved:'توکن کار می‌کند و ذخیره شد. دامنه‌هایی که می‌تواند ویرایش کند: {0}\n\nCaddy یک بار restart می‌شود تا توکن را بخواند. اگر Caddy هنوز ماژول کلودفلر ندارد، با دکمهٔ زیر توکن اضافه‌اش کنید.',
  confirm_cf_module:'ماژول DNS کلودفلر به Caddy اضافه شود؟\n\nسرور یک نسخهٔ Caddy همراه این ماژول را دانلود می‌کند (از caddyserver.com یا نسخهٔ آمادهٔ Smart-Caddy در GitHub، حدود ۵۰ مگابایت)، نسخهٔ قبلی را نگه می‌دارد و Caddy را restart می‌کند - سایت‌ها یک ثانیه قطع می‌شوند. بستهٔ caddy قفل می‌شود تا apt آن را برنگرداند.',
  cf_module_started:'در حال افزودن ماژول - تا دو دقیقه طول می‌کشد. در پایان Caddy restart می‌شود؛ نتیجه در گزارش تغییرات می‌آید و این صفحه خودش به‌روز می‌شود.',
  confirm_cf_clear:'توکن کلودفلر از این سرور حذف شود؟', done_ok:'انجام شد',
  tab_overview_d:'وضعیت Caddy، سایت‌ها و گواهی‌هایشان در یک نگاه. این صفحه هر ۲۰ ثانیه خودش به‌روز می‌شود.',
  tab_sites_d:'همهٔ دامنه‌هایی که Caddy روی این سرور سرویس می‌دهد. با کلیک روی هر کدام، کنار لیست می‌بینی و ویرایشش می‌کنی؛ «کانفیگ» متن خام Caddyfile را باز می‌کند و Caddy قبل از اعمال، آن را بررسی می‌کند.',
  tab_add_d:'سه قدم: نوع سایت را انتخاب کن، دامنه و مقصدش را بنویس، بعد گواهی را ببین. فقط دامنه و مقصد اصلی لازم است.',
  tile_sites_s:'دامنهٔ فعال', tile_certs_s:'گواهی HTTPS معتبر', tile_exp_s:'Caddy خودش تمدیدشان می‌کند', tile_cf_s:'بلاک قابل وارد کردن',
  qa_add:'افزودن سایت', qa_add_d:'یک دامنه را به یک برنامه، پنل، پوشه یا سایت دیگر وصل کنید.',
  qa_cdn:'مخفی کردن کانفیگ پشت Cloudflare', qa_cdn_d:'کانفیگ‌های XHTTP، gRPC، WebSocket یا HTTPUpgrade را از ابر نارنجی رد کنید تا فقط IP کلودفلر دیده شود.',
  qa_doctor:'بررسی کامل', qa_doctor_d:'پورت‌ها، دسترسی فایل‌ها، گواهی‌ها، DNS و fallbackهای Xray یک‌جا بررسی می‌شوند.',
  sec_basic:'آدرس و مقصد', sec_basic_d:'کاربر چه دامنه‌ای را باز می‌کند و Caddy او را به کجا می‌فرستد.',
  sec_opts:'گواهی و تنظیمات', sec_opts_d:'پیش‌فرض‌ها برای تقریباً همهٔ سایت‌ها مناسب‌اند. فقط وقتی لازم است تغییرشان دهید.',
  sec_mode:'نوع سایت', sec_mode_d:'گزینه‌ای را که این سایت را توصیف می‌کند تیک بزنید. برای سایت یا برنامهٔ معمولی هر سه را خالی بگذارید.',
  routes_none:'مسیری تعریف نشده - همهٔ درخواست‌ها به مقصد اصلی می‌روند.',
  rt_http:'HTTP / WS / HTTPUpgrade', rt_h2c:'XHTTP / gRPC (h2c)',
  what_t:'چه چیزی را آنلاین می‌کنید؟',
  k_web:'سایت یا برنامه', k_panel:'پنل x-ui / 3x-ui', k_direct:'کانفیگ Xray مستقیم روی 443', k_inbound:'کانفیگ Xray از طریق CDN',
  k_web_d:'یک پورت، پوشه یا سایت دیگر روی یک دامنه', k_panel_d:'پورت پنل، مسیر و ساب از خود x-ui خوانده می‌شود',
  k_inbound_d:'مسیر مخفی به اینباند WS / XHTTP پشت Cloudflare', k_direct_d:'Caddy اسم را مستقیم به یک اینباند x-ui می‌دهد (Reality / TLS)',
  st_1:'نوع سایت', st_2:'دامنه و مقصد', st_3:'گواهی و تنظیمات', st_next:'بعدی', st_back:'قبلی',
  as_t:'مرورگر چه می‌بیند', as_kind:'نوع', as_domain:'دامنه', as_target:'مقصد', as_path:'مسیر', as_routes:'مسیرها', as_cert:'گواهی',
  as_type:'حالت', as_ib:'اینباند', as_brw:'مرورگری که این آدرس را باز کند این را می‌بیند: {0}',
  as_brw_none:'دامنه و مقصد را بنویس تا ببینی مرورگر چه می‌بیند', as_plain:'ندارد، HTTP ساده', as_xray:'دست Xray', as_web:'سایت معمولی',
  sd_search:'جست‌وجو', sd_all:'همه', sd_warn:'هشدار', sd_cdn:'CDN', sd_panel:'پنل', sd_off:'غیرفعال', sd_none:'سایتی پیدا نشد',
  sd_pick:'یک سایت را از لیست انتخاب کن تا همین‌جا ببینی و ویرایشش کنی', sd_routes:'{0} مسیر', sd_route1:'1 مسیر', sd_rw:'یک مسیر به اینباندش نمی‌خورد',
  howto_t:'راهنمای پر کردن فرم',
  howto_web:'<ol><li><b>دامنه</b>: آدرسی که کاربر باز می‌کند، مثلاً <code>app.example.com</code>. رکورد A آن باید به IP همین سرور اشاره کند.</li><li><b>مقصد اصلی</b>: پورت برنامه روی همین سرور، مثلاً <code>8088</code>؛ یا یک پوشه (<code>/var/www/site</code>)، یک سایت دیگر (<code>example.com</code>) یا <code>redirect:https://x.com</code>.</li><li><b>مسیرها</b> فقط وقتی لازم است که یک مسیر باید جای دیگری برود، مثلاً <code>/dns-query/</code> ← <code>8000</code>.</li><li>ذخیره کنید. گواهی را Caddy خودش می‌گیرد.</li></ol>',
  howto_panel:'<ol><li><b>ساده‌ترین راه</b>: دامنه را بنویسید و دکمهٔ <b>پر کردن خودکار از x-ui همین سرور</b> را بالا بزنید؛ پورت، مسیر پایه و ساب خودکار پر می‌شوند. قدم‌های زیر همان کاری است که این دکمه انجام می‌دهد.</li><li><b>اول در x-ui</b> (تنظیمات پنل): Listen IP را <code>127.0.0.1</code> بگذارید و فیلدهای مسیر گواهی و کلید پنل را <b>خالی</b> کنید؛ HTTPS را Caddy می‌دهد. در تب Subscription هم همین کار را بکنید.</li><li><b>دامنه</b>: آدرس پنل، مثلاً <code>panel.example.com</code>.</li><li><b>پورت پنل</b>: فقط عدد، مثلاً <code>2053</code>؛ هیچ‌وقت مسیر ننویسید. اگر x-ui هنوز گواهی خودش را دارد بنویسید <code>https://127.0.0.1:2053</code>.</li><li><b>مسیر پایهٔ پنل</b> (کنار پورت): همان <i>Web Base Path</i> پنل، مثلاً <code>/5wSobQvUFuNy4zBUcc</code>.</li><li><b>ساب</b>: یک مسیر با نوع <b>وب / ساب</b> اضافه کنید: مسیر = <i>Sub Path</i> در x-ui (مثلاً <code>/sub/</code>)، مقصد = پورت ساب (مثلاً <code>2096</code>). در x-ui مقدار <i>Sub URI</i> را <code>https://panel.example.com/sub/</code> بگذارید.</li><li>تیک <b>پنل مدیریتی</b> (بخش ۴) خودکار زده شده است. ذخیره کنید و <code>https://panel.example.com/&lt;مسیر پایه&gt;/</code> را باز کنید.</li></ol>',
  howto_inbound:'<ol><li><b>در x-ui</b>: یک اینباند با transport <b>WebSocket</b>، <b>HTTPUpgrade</b>، <b>XHTTP</b> یا <b>gRPC</b> بسازید؛ Listen IP <code>127.0.0.1</code>؛ Security <code>none</code> (TLS را Caddy انجام می‌دهد)؛ یک path طولانی و تصادفی مثل <code>/k8Jq2xVt</code> (در gRPC: یک service name).</li><li><b>دامنه</b>: اسمی که کلاینت به آن وصل می‌شود. در Cloudflare ابرش نارنجی باشد (تا صدور گواهی خاکستری).</li><li><b>مقصد اصلی</b>: چیزی که بازدیدکنندهٔ معمولی می‌بیند، مثلاً <code>redirect:https://github.com</code> یا پورت یک سایت.</li><li><b>مسیر</b>: مسیر = path اینباند، تیک نوع transport اینباند را بزنید، مقصد = پورت اینباند. علامت <code>*</code> خودکار اضافه می‌شود.</li><li>در لینک اشتراک x-ui: address = دامنه (یا یک IP تمیز Cloudflare)، پورت <code>443</code>، TLS روشن، SNI و Host = دامنه.</li></ol>',
  rk_web:'وب / ساب', rk_ws:'WebSocket / HTTPUpgrade', rk_h2c:'XHTTP / gRPC',
  rr_open:'قابل باز شدن', rr_inb:'اینباند', rr_name:'نام (اختیاری)',
  tag_off:'غیرفعال', act_disable:'غیرفعال کردن', act_enable:'فعال کردن', rt_on:'فعال', rt_off:'غیرفعال', toast_disabled:'غیرفعال شد', toast_enabled:'فعال شد',
  rh_web:'سایت، API یا ساب x-ui: مسیر مثلاً <code>/sub/</code>، مقصد = پورت آن، مثلاً <code>2096</code>.',
  rh_ws:'مسیر = path اینباند در x-ui (مثلاً <code>/gaming</code>)، مقصد = پورت اینباند.',
  rh_h2c:'XHTTP: همان path اینباند. gRPC: <code>/</code> + service name. مقصد = پورت اینباند؛ Caddy بدون بافر استریم می‌کند.',
  route_auto:'مسیر را همان‌طور که در x-ui یا برنامه است بنویسید؛ <code>/</code> اول و <code>*</code> آخر (یعنی همهٔ زیرمسیرها) خودکار اضافه می‌شوند.',
  sec_extra:'خطوط اضافهٔ Caddy',
  f_aliases:'اسم‌های دیگر این سایت', f_aliases_h:'اسم‌هایی که همین سایت را نشان می‌دهند، مثلاً <code>www.example.com</code>. با کاما یا فاصله جدا کنید. هر کدام گواهی خودش را می‌گیرد.',
  c_noenc:'بدون فشرده‌سازی', c_noenc_h:'صفحه‌ها همان‌طور که هستند فرستاده می‌شوند، فشرده نمی‌شوند. فقط برای بررسی‌کننده‌هایی که HTML خام را می‌خوانند، مثل بررسی اینماد.',
  f_blocks:'بلوک‌های دیگر این فایل', f_blocks_h:'بلوک‌های Caddy بیرون از خود سایت، دقیقاً همان‌طور که نوشته شده‌اند حفظ می‌شوند - مثلاً بلوک <code>http://</code> خود سایت که یک فایل بررسی را روی HTTP ساده می‌دهد. اگر یکی از آن‌ها بلوک <code>http://</code> همین سایت باشد، بلوک redirect خودکار کنارش نوشته نمی‌شود.',
  sec_extra_d:'پیشرفته و معمولاً خالی. این خطوط دقیقاً همان‌طور که نوشته شده‌اند داخل سایت قرار می‌گیرند، مثلاً <code>header -Server</code> یا یک <code>import</code>. اگر سایتی از قبل چنین خطوطی دارد اینجا نشان داده می‌شوند و موقع ذخیره حفظ می‌شوند.',
  note_drop:'ذخیره از فرم این بخش‌ها را که فرم نمی‌تواند نشان دهد حذف می‌کند: {0}. برای حفظ آن‌ها، این سایت را به‌صورت کد ویرایش کنید.',
  open_code:'ویرایش به‌صورت کد',
  tab_reality:'ریالیتی', rl_sync:'همگام‌سازی',
  rl_d:'کانفیگ‌های ریالیتی x-ui روی پورت 443 کنار سایت‌ها؛ خودکار تنظیم و همگام می‌شوند.',
  rl_none:'روی این سرور اینباند ریالیتی در x-ui نیست.', rl_noxui:'روی این سرور x-ui نیست.',
  rl_nofront:'ریالیتی روی 443 به برنامه‌ای روی 443 نیاز دارد که از روی اسم پخش کند. اینجا برنامهٔ دیگری 443 را گرفته، پس ریالیتی روی پورت خودش می‌ماند.',
  rl_on:'روی 443', rl_off:'روی 443 نیست', rl_wait:'منتظر همگام‌سازی', rl_public:'روی همهٔ آدرس‌ها گوش می‌دهد',
  rl_port:'پورت داخلی', rl_links:'لینک‌های اشتراک', rl_nolinks:'ندارد - x-ui آدرس ساب را می‌گذارد',
  rl_take:'برداشتن از 443', rl_take_confirm:'اینباند {0} از روی پورت 443 برداشته شود؟ برمی‌گردد روی پورت خودش ({1}) روی همهٔ آدرس‌ها، لینک‌هایش هم به همان پورت برمی‌گردد و Caddy دوباره خودش این اسم را به مرورگرها جواب می‌دهد. x-ui چند ثانیه ری‌استارت می‌شود؛ بعدش کاربرها ساب را آپدیت کنند.',
  rl_put:'ببر روی 443', rl_confirm:'اینباند {0} روی 127.0.0.1 برود و روی 443 سرویس بدهد؟ x-ui و دیگارد چند ثانیه ری‌استارت می‌شوند؛ بعدش کاربرها ساب را آپدیت کنند.',
  rl_synced:'با x-ui همگام است.', rl_pending:'x-ui تغییر کرده - همگام‌سازی خودکار بعدی (حداکثر یک دقیقه) اعمالش می‌کند، یا «همگام‌سازی» را بزنید.',
  rl_sni_t:'مسیریاب SNI خود Caddy',
  rl_sni_d:'این سرور DNSGuard ندارد و خود Caddy پورت 443 را گرفته. با روشن کردن این گزینه، Caddy پورت‌های 443 و 80 را از روی اسم دامنه پخش می‌کند (ماژول caddy-l4): SNI ریالیتی مستقیم به اینباندش می‌رود و بقیه مثل قبل به سایت‌ها. Caddy یک بار ماژول را دانلود می‌کند (حدود 40 مگ) و چند ثانیه ری‌استارت می‌شود.',
  rl_sni_on:'روشن کن', rl_sni_off:'خاموش کردن مسیریاب SNI خود Caddy', rl_sni_working:'در حال انجام… Caddy ری‌استارت می‌شود؛ این صفحه خودش به‌روز می‌شود.',
  rl_sni_confirm:'مسیریاب SNI خود Caddy روشن شود؟ Caddy چند ثانیه ری‌استارت می‌شود.',
  rl_sni_offconfirm:'مسیریاب خاموش شود؟ کانفیگ‌های ریالیتی روی 443 تا وقتی پورت جدا نگیرند کار نمی‌کنند.',
  rl_router_caddy:'مسیریاب: خود Caddy (caddy-l4).', rl_router_dnsguard:'مسیریاب: DNSGuard.',
  rl_how:'چطور کار می‌کند',
  rl_how_d:'<ol><li>در x-ui یک اینباند ریالیتی بسازید با <b>Listen IP</b> <code>127.0.0.1</code>، یک پورت آزاد دلخواه و یک <b>target / SNI</b> مثل <code>www.cloudflare.com</code>.</li><li>حداکثر یک دقیقه بعد، مسیریاب (DNSGuard یا Caddy) آن SNI را روی 443 مستقیم به آن می‌دهد و لینک اشتراکش پورت <code>443</code> می‌شود.</li><li>SNI را عوض کنید یا اینباند را پاک کنید - خودش دنبال می‌کند. هر ریالیتی یک SNI جدا لازم دارد.</li><li>اینباندی که روی همهٔ آدرس‌ها گوش می‌دهد روی پورت خودش می‌ماند؛ دکمهٔ <b>ببر روی 443</b> منتقلش می‌کند.</li></ol>',
  up_title:'به‌روزرسانی', up_d:'آخرین نسخهٔ منتشرشدهٔ Smart-Caddy را روی همین سرور نصب می‌کند؛ SSH لازم نیست. سایت‌ها روشن می‌مانند و فقط پنل چند ثانیه ری‌استارت می‌شود.',
  up_check:'بررسی به‌روزرسانی', up_go:'به‌روزرسانی کن', up_checking:'در حال بررسی…',
  up_none:'به‌روز است: v{0} (بیلد {1}).', up_avail:'نسخهٔ جدید آماده است: v{0} ← v{1} (بیلد {2} ← {3}).',
  up_confirm:'Smart-Caddy روی این سرور همین الان به‌روز شود؟ پنل چند ثانیه ری‌استارت می‌شود.',
  up_started:'در حال به‌روزرسانی… این صفحه چند ثانیه دیگر خودش دوباره باز می‌شود.',
  up_recent:'تغییرات اخیر', up_next:'در نسخهٔ جدید', news_title:'تازه‌های نسخهٔ {0}', news_ok:'باشه',
  xui_fill:'پر کردن خودکار از x-ui همین سرور', xui_fill_h:'پورت پنل، مسیر پایه و ساب را از x-ui می‌خواند؛ لازم نیست چیزی تایپ کنید.',
  xui_none:'روی این سرور x-ui پیدا نشد (/etc/x-ui/x-ui.db).',
  xui_done:'از x-ui پر شد: پنل روی پورت <b>{0}</b>، مسیر پایه <code>{1}</code>{2}. دامنه را چک کنید و ذخیره بزنید.',
  xui_done_sub:'، ساب <code>{0}</code> ← پورت <b>{1}</b>',
  xui_uri:'در x-ui ← تنظیمات ← Subscription مقدار <b>Sub URI</b> را <code>{0}</code> بگذارید (الان: <code>{1}</code>)؛ وگرنه لینک‌هایی که x-ui می‌دهد به جای اشتباه می‌روند.',
  xui_listen:'پیشنهاد: در x-ui مقدار <b>Listen IP</b> پنل و ساب را <code>127.0.0.1</code> بگذارید تا فقط از طریق همین دامنه در دسترس باشند.',
  t_panel:'پورت پنل', t_inbound:'چیزی که بازدیدکنندهٔ معمولی می‌بیند',
  p_panel:'مسیر پایهٔ پنل (Web Base Path)',
  err_panel_path:'مقصد اصلی پنل، پورت آن است (مثلاً 2053)؛ مسیری مثل {0} باید در فیلد مسیر پایه باشد. به آنجا منتقل شد؛ پورت را وارد کنید.',
  f_routes_types:'نوع مسیر: <b>HTTP / WS / HTTPUpgrade</b> برای سایت‌ها و اینباندهای WebSocket و HTTPUpgrade · <b>XHTTP / gRPC (h2c)</b> برای اینباندهای XHTTP و gRPC در Xray؛ Caddy با HTTP/2 بدون رمز به آن‌ها وصل می‌شود و بدون بافر استریم می‌کند. خود اینباند روی <code>127.0.0.1</code> با security <code>none</code> گوش می‌دهد و TLS را Caddy انجام می‌دهد.',
  diag_empty:'هنوز چیزی نیست. عیب‌یابی را اجرا کنید یا هر کاری در پنل انجام دهید؛ خروجی‌اش اینجا می‌آید.',
  g_title:'سرور را پشت Cloudflare مخفی کنید',
  g_intro:'Caddy را بین Cloudflare و یک اینباند Xray قرار دهید. کلاینت‌ها به Cloudflare وصل می‌شوند؛ پینگ دامنه IP کلودفلر را برمی‌گرداند ولی ترافیک همچنان از همین سرور خارج می‌شود. روی یک دامنه می‌شود چند کانفیگ گذاشت، هر کدام روی مسیر مخفی خودش.',
  g_which:'کدام کانفیگ‌ها از Cloudflare رد می‌شوند', g_th_type:'ترنسپورت', g_th_cdn:'پشت CDN', g_th_route:'نوع مسیر در اینجا', g_th_note:'توضیحات',
  g_yes:'بله', g_no:'خیر',
  g_n_xhttp:'حالت <code>packet-up</code> همه‌جا کار می‌کند. <code>auto</code> و <code>stream-up</code> به روشن بودن gRPC در Cloudflare هم نیاز دارند.',
  g_n_grpc:'در Cloudflare گزینهٔ <b>Network → gRPC</b> را روشن کنید. مسیر: <code>/serviceName/*</code>.',
  g_n_ws:'بدون تنظیم اضافه کار می‌کند. ALPN کلاینت: <code>http/1.1</code>.',
  g_n_hu:'مثل WebSocket. ALPN کلاینت: <code>http/1.1</code>.',
  g_n_no:'Cloudflare فقط HTTP را رد می‌کند. این‌ها باید مستقیم به سرور وصل شوند.',
  g_s1_t:'اینباند را در x-ui آماده کنید',
  g_s1:'<ul><li><b>Listen</b>: <code>127.0.0.1</code> و یک پورت آزاد، مثلاً <code>3103</code></li><li><b>Security</b>: <code>none</code> - TLS روی Caddy تمام می‌شود. اینباندی که TLS خودش را نگه دارد، <code>pinnedPeerCertSha256</code> را داخل لینک می‌گذارد و پشت Cloudflare این pin هیچ‌وقت جور نمی‌شود</li><li><b>Path</b>: یک مسیر تصادفی بلند، مثلاً <code>/k8Jq2xVt</code></li><li><b>Host</b>: دامنهٔ CDN شما، مثلاً <code>cdn.example.com</code></li></ul>',
  g_s2_t:'سایت را اینجا اضافه کنید',
  g_s2:'<ul><li><b>دامنه</b>: <code>cdn.example.com</code> (ابر هنوز خاکستری)</li><li><b>مقصد اصلی</b>: یک سایت پوششی مثل <code>redirect:https://www.google.com</code> تا خود دامنه عادی به نظر برسد</li><li><b>مسیر</b>: <code>/k8Jq2xVt*</code> ← <code>3103</code> با نوع مسیر مطابق جدول بالا</li><li>کانفیگ‌های بیشتر: برای هر کدام یک مسیر دیگر روی همین دامنه</li></ul>',
  g_s3_t:'Cloudflare را روشن کنید',
  g_s3:'<ul><li>صبر کنید تا سایت گواهی بگیرد، بعد ابر را <b>نارنجی</b> کنید</li><li><b>SSL/TLS</b> ← <code>Full (strict)</code></li><li><b>Network</b> ← gRPC <b>روشن</b> (برای gRPC و حالت‌های stream در XHTTP) و WebSockets روشن</li><li><b>Always Use HTTPS</b> را خاموش نگه دارید تا Caddy بتواند گواهی را از پورت 80 تمدید کند</li></ul>',
  g_s4_t:'لینک کلاینت',
  g_s4:'<p>در x-ui ← <b>Hosts</b> (یا External Proxy) برای اینباند یک ردیف بسازید تا لینک‌های ساب درست ساخته شوند:</p><ul><li>آدرس <code>cdn.example.com</code> یا یک IP تمیز کلودفلر · پورت <code>443</code></li><li>Security <code>tls</code>، SNI و Host برابر <code>cdn.example.com</code>، fingerprint <code>chrome</code></li><li>ALPN برای XHTTP و gRPC <code>h2,http/1.1</code> و برای WebSocket و HTTPUpgrade <code>http/1.1</code></li></ul>',
  g_s5_t:'تست کنید',
  g_s5:'<ul><li><code>ping cdn.example.com</code> باید IP کلودفلر را نشان دهد</li><li>وقتی با کانفیگ وصل هستید، سایت‌های what-is-my-IP باید IP همین سرور را نشان دهند</li><li><code>curl -I https://cdn.example.com/k8Jq2xVt</code> باید <code>400</code> یا <code>404</code> با <code>server: cloudflare</code> بدهد؛ این جواب از خود Xray است، یعنی مسیر درست کار می‌کند. <code>502</code> یعنی اینباند گوش نمی‌دهد</li></ul>'
}};

let LANG = 'en';
try { LANG = localStorage.getItem('sc-lang') || ''; } catch(_) {}
if (!I18N[LANG]) LANG = (navigator.language || '').startsWith('fa') ? 'fa' : 'en';

function t(k, ...a){
  let s = I18N[LANG][k] ?? I18N.en[k] ?? k;
  a.forEach((v, i) => { s = s.split('{' + i + '}').join(v); });
  return s;
}

// one button: auto (follows the system) -> dark -> light
const THEME_ICON = {auto:'<path d="M12 3a9 9 0 1 0 0 18z" fill="currentColor"/><circle cx="12" cy="12" r="9"/>',
  dark:'<path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z"/>',
  light:'<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>'};
function themeBtn(){
  const b = $('#btn-theme'); if (!b) return;
  const v = document.documentElement.getAttribute('data-pick') || 'auto';
  b.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round">' + THEME_ICON[v] + '</svg><span>' + esc(t('th_' + v)) + '</span>';
  b.title = t('th_' + v + '_h');
}
$('#btn-theme').onclick = () => { window.scTheme && scTheme(); themeBtn(); };
function applyLang(){
  themeBtn();
  document.documentElement.lang = LANG;
  document.documentElement.dir = LANG === 'fa' ? 'rtl' : 'ltr';
  document.querySelectorAll('[data-t]').forEach(e => e.textContent = t(e.dataset.t));
  // static, trusted strings that carry <code>/<b> markup
  document.querySelectorAll('[data-th]').forEach(e => e.innerHTML = t(e.dataset.th));
  document.querySelectorAll('[data-lang]').forEach(b => b.classList.toggle('on', b.dataset.lang === LANG));
  // phone layout of the comparison table: each cell carries its column name
  document.querySelectorAll('table.cmp').forEach(tb => {
    const heads = [...tb.querySelectorAll('thead th')].map(th => th.textContent);
    tb.querySelectorAll('tbody tr').forEach(tr => [...tr.children].forEach((td, i) => td.dataset.l = heads[i] || ''));
  });
  navTexts();
  formTexts();
  const pl = $('#f-path-lbl'); if (pl) pl.placeholder = t('rr_name');
  renderPreview(DRAFT || BRAND);
  if (STATE) render(STATE);
  if (LOG) renderLog(LOG);
  if (RL) renderReality();
  if (STATE) renderNews();
}

document.querySelectorAll('[data-lang]').forEach(b => b.onclick = () => {
  LANG = b.dataset.lang;
  try { localStorage.setItem('sc-lang', LANG); } catch(_) {}
  applyLang();
});

// ---------------------------------------------------------------- helpers
let busy = false, STATE = null, LOG = null, SITES = [];
let EDITING = null;          // the site object being edited, null while adding
let SEL = null, FILT = 'all', ROWS = [];   // Sites tab: the picked domain, the filter chip, one row per site
let XRAY_TOUCHED = false;    // once the user sets it themselves, stop guessing

// ---------------------------------------------------------------- tabs
const TABS = ['overview', 'sites', 'add', 'certs', 'reality', 'caddyfile', 'guide', 'diag', 'log', 'settings'];
let TAB = 'overview';

function setTab(name, push){
  if (!TABS.includes(name)) name = 'overview';
  if (name === 'add' && EDITING){ SEL = null; stopEdit(); }   // the form goes back to adding
  if (name === 'caddyfile' && $('#tab-btn-caddyfile').hidden) name = 'sites';
  const moved = name !== TAB;
  TAB = name;
  document.querySelectorAll('#tabs [data-tab]').forEach(b => {
    const on = b.dataset.tab === name;
    b.classList.toggle('on', on);
    b.setAttribute('aria-selected', on ? 'true' : 'false');
  });
  document.querySelectorAll('main > .tab').forEach(s => s.classList.toggle('on', s.id === 'tab-' + name));
  if (name === 'diag') $('#b-diag').hidden = true;
  if (name === 'reality') loadReality();
  try { localStorage.setItem('sc-tab', name); } catch(_) {}
  if (push !== false && location.hash !== '#' + name) history.replaceState(null, '', '#' + name);
  if (moved) window.scrollTo({top: 0, behavior: 'smooth'});
}
document.querySelectorAll('#tabs [data-tab]').forEach(b => b.onclick = () => { setTab(b.dataset.tab); navOpen(false); navShut(); });

// side menu: pinned open, or a rail that opens on hover (saved per browser); a drawer on phones
let PIN = false;
try { PIN = localStorage.getItem('sc-pin') !== '0'; } catch(_) {}   // open with names unless folded by hand
function navTexts(){
  document.documentElement.classList.toggle('pin', PIN);
  const pin = $('#btn-pin');
  pin.title = t(PIN ? 'nav_unpin' : 'nav_pin');
  pin.setAttribute('aria-label', pin.title);
  pin.setAttribute('aria-pressed', PIN ? 'true' : 'false');
  $('#btn-menu').title = t('nav_menu');
  // the closed rail shows icons only, so each one carries its name
  document.querySelectorAll('#tabs button').forEach(b => {
    const l = b.querySelector('span:not(.badge)'); if (l) b.title = l.textContent; });
}
function navOpen(on){
  document.documentElement.classList.toggle('navopen', on);
  $('#btn-menu').setAttribute('aria-expanded', on ? 'true' : 'false');
}
// an unpinned menu folds back as soon as a tab is clicked with the mouse,
// and only opens again once the mouse has left it and come back
function navShut(){
  const nav = $('#tabs');
  if (PIN || !matchMedia('(min-width:901px)').matches || !nav.matches(':hover')) return;
  if (nav.contains(document.activeElement)) document.activeElement.blur();
  document.documentElement.classList.add('navshut');
}
$('#tabs').addEventListener('mouseleave', () => document.documentElement.classList.remove('navshut'));
$('#btn-pin').onclick = () => {
  PIN = !PIN;
  try { localStorage.setItem('sc-pin', PIN ? '1' : '0'); } catch(_) {}
  navTexts();
};
$('#btn-menu').onclick = () => navOpen(!document.documentElement.classList.contains('navopen'));
$('#scrim').onclick = () => navOpen(false);
document.addEventListener('keydown', e => { if (e.key === 'Escape') navOpen(false); });
document.querySelectorAll('[data-goto]').forEach(b => b.onclick = () => setTab(b.dataset.goto));
window.addEventListener('hashchange', () => setTab(location.hash.slice(1), false));

// Latin words and numbers isolated, so 'SSL توسط Caddy · 87 روز مانده' reads in the right order
function bd(s){ return String(s).split(/([A-Za-z0-9][A-Za-z0-9.:\/_+-]*)/).map((p, i) => i % 2 ? '<bdi dir="ltr">' + esc(p) + '</bdi>' : esc(p)).join(''); }
function esc(s){
  return String(s).replace(/[&<>"']/g, c =>
    ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
}

function toast(msg, bad){
  document.querySelectorAll('.toast').forEach(x => x.remove());
  const el = document.createElement('div');
  el.className = 'toast' + (bad ? ' bad' : '');
  el.textContent = msg;
  document.body.appendChild(el);
  setTimeout(() => el.remove(), 5200);
}

// Colour CLI output the way a terminal does.
function paint(text){
  return text.split('\n').map(line => {
    const e = esc(line);
    if (/^\s*\[\s*ok\s*\]/.test(line)) return '<span class="ln-ok">'   + e + '</span>';
    if (/^\s*\[warn\]/.test(line))       return '<span class="ln-warn">' + e + '</span>';
    if (/^\s*\[fail\]/.test(line))       return '<span class="ln-bad">'  + e + '</span>';
    if (/^\s*==.*==\s*$/.test(line))      return '<span class="ln-hdr">'  + e + '</span>';
    if (/^\s{4,}\S/.test(line))           return '<span class="ln-dim">'  + e + '</span>';
    return e;
  }).join('\n');
}

function paintDiff(text){
  return text.split('\n').map(line => {
    const e = esc(line);
    if (/^(\+\+\+|---) /.test(line)) return '<span class="d-file">' + e + '</span>';
    if (line.startsWith('@@'))        return '<span class="d-hunk">' + e + '</span>';
    if (line.startsWith('+'))         return '<span class="d-add">'  + e + '</span>';
    if (line.startsWith('-'))         return '<span class="d-del">'  + e + '</span>';
    return e;
  }).join('\n');
}

// Output always lands in the Diagnostics tab. A failure opens it; anything
// else just marks the tab, so the page you are on stays put.
function show(title, text, fail){
  $('#out-title').textContent = title;
  $('#out').innerHTML = text ? paint(text) : esc(t('no_output'));
  $('#out-idle').hidden = true;
  $('#out').hidden = false;
  if (fail) setTab('diag');
  else if (TAB !== 'diag') $('#b-diag').hidden = false;
}

async function api(path, body){
  const r = await fetch(path, body ? {
    method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify(body)
  } : {});
  if (r.status === 401) { location.reload(); return {}; }   // session expired
  return r.json();
}

// ---------------------------------------------------------------- state
function certTag(s){
  if (s.cert === 'pending')  return '<span class="tag warn">' + esc(t('tag_pending')) + '</span>';
  if (s.cert === 'internal') return '<span class="tag warn">' + esc(t('tag_internal')) + '</span>';
  if (s.cert === 'xray')     return '<span class="tag">' + esc(t('tag_xray')) + '</span>';
  if (s.cert === 'none')     return '<span class="tag">' + esc(t('tag_none')) + '</span>';
  // days left, coloured as it gets close; the full date is in the tooltip
  let left = '', cls = 'ok';
  if (s.expires){
    const days = Math.floor((Date.parse(s.expires) - Date.now()) / 864e5);
    if (!isNaN(days)){
      left = ' · ' + bd(t('days_left', days));
      cls = days < 7 ? 'bad' : days < 21 ? 'warn' : 'ok';
    }
  }
  const title = s.expires ? ' title="' + esc(s.expires) + '"' : '';
  if (s.cert === 'certbot')
    return '<span class="ssl"><span class="tag warn"' + title + '>certbot' + left + '</span>'
         + '<button type="button" class="link mini" data-cert="' + esc(s.domain) + '">' + bd(t('to_caddy')) + '</button></span>';
  return '<span class="ssl"><span class="tag ' + cls + '"' + title + '>' + bd(t('cert_by_caddy')) + left + '</span>'
       + '<button type="button" class="link mini" data-renew="' + esc(s.domain) + '">' + esc(t('renew')) + '</button></span>';
}

async function load(){
  const d = await api('api/state');
  if (!d || !d.sites) return;
  STATE = d;
  // another browser may have changed the identity; never clobber an unsaved draft
  if (d.brand && !DRAFT && JSON.stringify(d.brand) !== JSON.stringify(BRAND)){
    BRAND = d.brand; applyBrand(BRAND); fillSettings(BRAND);
  }
  render(d);
  renderNews();
  maybeShowNews(d);
}

function render(d){
  $('#dot').className = 'dot ' + (d.caddy_running ? 'up' : 'down');
  $('#status').textContent = t(d.caddy_running ? 'caddy_running' : 'caddy_down');
  $('#meta').textContent = 'v' + d.version + (d.front_ip ? ' · ' + d.front_ip : '');

  // Something else on the web ports means a plain site can never bind. Say
  // so once, up front, and pre-tick the option that actually works here.
  const p = d.ports || {};
  const busy443 = p['443'] && p['443'] !== 'caddy';
  const busy80  = p['80']  && p['80']  !== 'caddy';
  if (d.front){
    // another program owns :80/:443 and hands our names to Caddy - normal
    // HTTPS sites work here, so no Xray hint and nothing pre-ticked
    $('#ports-text').innerHTML = t('front_text', '<b>' + esc(d.front.name) + '</b>', '<code>127.0.0.1:' + esc(d.front.port) + '</code>');
    $('#ports-note').hidden = false;
  } else if (busy443 || busy80){
    const who = [busy80 ? ':80 (' + esc(p['80']) + ')' : '',
                 busy443 ? ':443 (' + esc(p['443']) + ')' : ''].filter(Boolean).join(' + ');
    $('#ports-text').innerHTML = t('ports_text', '<code>' + who + '</code>');
    $('#ports-note').hidden = false;
    if (!EDITING && !XRAY_TOUCHED) $('#f-xray').checked = true;
  } else {
    $('#ports-note').hidden = true;
  }

  renderTiles(d);
  renderCaddyfile(d.caddyfile || []);
  renderCerts(d.sites);
  renderCf(d.cloudflare);

  SITES = d.sites;
  const cfBad = !!(d.cloudflare && d.cloudflare.token && d.cloudflare.valid === false);
  const cfSites = d.sites.filter(s => s.cert_via === 'cloudflare').map(s => s.domain);
  $('#cf-note').hidden = !(cfBad && cfSites.length);
  if (cfBad && cfSites.length)
    $('#cf-note-text').innerHTML = t('cf_bad_note', cfSites.map(x => '<code>' + esc(x) + '</code>').join(', ')) + ' ';
  if (EDITING && !d.sites.some(x => x.domain === EDITING.domain)){ SEL = null; stopEdit(); }
  $('#tab-btn-reality').hidden = !d.xui;
  kindTexts();      // the x-ui button needs to know whether x-ui is here
  $('#b-sites').textContent = d.sites.length;
  const dh = directHtml(d);
  if (!d.sites.length){
    const any = (d.caddyfile || []).some(b => b.importable);
    $('#sites').innerHTML = '<div class="empty glass card">' + esc(t(any ? 'no_sites_cf' : 'no_sites')) + '</div>' + dh;
    return;
  }

  const EXT_IC = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14 5h5v5"/><path d="M10 14L19 5"/><path d="M19 14v4a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1h4"/></svg>';
  const routeHref = (scheme, domain, p) => {
    let clean = (p || '').replace(/\*+$/, '');
    if (!clean.startsWith('/')) clean = '/' + clean;
    return scheme + domain + clean;
  };
  const shortTgt = tgt => {
    const m = (tgt || '').match(/^(?:(?:https?|h2c):\/\/)?(?:127\.0\.0\.1|localhost)(:\d+)$/);
    if (m) return m[1];
    if (/^redirect:/i.test(tgt || '')) return 'redir';
    return tgt || '';
  };
  const routeOpenable = r => typeof r.openable === 'boolean'
    ? r.openable
    : !(r.kind === 'ws' || r.kind === 'h2c' || /^h2c:\/\//.test(r.target || '') || r.inbound);

  ROWS = [];
  d.sites.forEach((s, i) => {
    const pth = s.paths.length ? s.paths[0] : '';
    const scheme = (s.cert === 'none') ? 'http://' : 'https://';
    const url = scheme + s.domain + pth + (pth && !pth.endsWith('/') ? '/' : '');
    const siteOpen = s.path_open !== false;
    let notes = certTag(s);
    for (const p of s.paths){
      const ph = routeHref(scheme, s.domain, p);
      if (siteOpen){
        notes += '<a class="tag sd-rt-a" href="' + esc(ph) + '" target="_blank" rel="noopener" title="' + esc(ph) + '">'
               + esc(t('tag_path')) + ' <span class="ltr">' + esc(p) + '</span>' + EXT_IC + '</a>';
      } else {
        notes += '<span class="tag">' + esc(t('tag_path')) + ' <span class="ltr">' + esc(p) + '</span></span>';
      }
    }
    notes += '<label class="rt-chk" data-rdom="' + esc(s.domain) + '" data-rpath=""><input type="checkbox"'
           + (siteOpen ? ' checked' : '') + '><span>' + esc(t('rr_open')) + '</span></label>';
    notes += '<button type="button" class="rt-tog' + (s.disabled ? '' : ' on') + '" data-stog="' + esc(s.domain)
           + '" data-en="' + (s.disabled ? '1' : '0') + '">' + esc(t(s.disabled ? 'rt_off' : 'rt_on')) + '</button>';
    if (s.paths.length){
      notes += '<input type="text" class="rt-lbl" maxlength="40" data-rdom="' + esc(s.domain) + '" data-rpath="" value="'
             + esc((s.path_label || '').trim()) + '" placeholder="' + esc(t('rr_name')) + '">';
    }
    if (s.behind_xray)   notes += '<span class="tag">' + esc(t('tag_behind_xray'))
                                + (s.listen_port ? ' :' + esc(s.listen_port) : '') + '</span>';
    if (s.sni)           notes += '<span class="tag cdn" title="' + esc(t(s.sni_fallback ? 'sni_fb_h' : 'sni_nofb_h', s.sni, s.sni_fallback)) + '">'
                                + esc(t('tag_sni')) + '</span>'
                                + (s.sni_fallback ? '' : '<span class="tag warn" title="' + esc(t('sni_nofb_h', s.sni)) + '">' + esc(t('tag_sni_nofb')) + '</span>');
    if (s.nobuffer)      notes += '<span class="tag">' + esc(t('tag_unbuffered')) + '</span>';
    if (s.insecure)      notes += '<span class="tag">' + esc(t('tag_insecure')) + '</span>';
    if (!s.form_ok)      notes += '<span class="tag warn">' + esc(t('tag_custom')) + '</span>';
    else if (s.custom)   notes += '<span class="tag">' + esc(t('tag_custom')) + '</span>';
    else if (s.imported) notes += '<span class="tag">' + esc(t('tag_imported')) + '</span>';
    let backend = s.target ? '<code>' + esc(s.target) + '</code>' : '<span class="tag">' + esc(t('sec_extra')) + '</span>';
    const sniIb = (s.sni && (d.direct || []).find(x => x.name === s.domain)) || {};
    if (s.sni){
      const ib = sniIb;
      const kind = ib.kind === 'reality' ? 'Reality' : ib.kind === 'tls' ? 'TLS' : (ib.kind || '');
      const what = '<bdi dir="ltr"><b>' + esc(ib.remark || (ib.id ? '#' + ib.id : '?')) + '</b>'
                 + (ib.id && ib.remark ? ' #' + esc(ib.id) : '')
                 + (kind ? ' · ' + esc(kind) : '') + ' · <code>' + esc(s.sni) + '</code></bdi>';
      backend = '<div>' + esc(t('sni_cli')) + '</div>'
              + '<div class="sline" title="' + esc(t('sni_ib_h')) + '">' + t('sni_ib', what) + '</div>'
              + '<div class="sline">' + t('sni_brw', sniSees(s)) + '</div>';
    }
    for (const r of s.routes){
      const rh = routeHref(scheme, s.domain, r.path);
      const op = routeOpenable(r);
      const rOff = !!r.disabled;
      const rlbl = (r.label || '').trim();
      const pathHtml = (op && !rOff && !s.disabled)
        ? '<a class="sd-rt-a" href="' + esc(rh) + '" target="_blank" rel="noopener" title="' + esc(rh) + '"><code>' + esc(r.path) + '</code>' + EXT_IC + '</a>'
        : '<code>' + esc(r.path) + '</code>';
      const lblInp = '<input type="text" class="rt-lbl" maxlength="40" data-rdom="' + esc(s.domain) + '" data-rpath="' + esc(r.path)
                   + '" value="' + esc(rlbl) + '" placeholder="' + esc(t('rr_name')) + '">';
      const chk = '<label class="rt-chk" data-rdom="' + esc(s.domain) + '" data-rpath="' + esc(r.path) + '">'
                + '<input type="checkbox"' + (op ? ' checked' : '') + '><span>' + esc(t('rr_open')) + '</span></label>';
      const tog = '<button type="button" class="rt-tog' + (rOff ? '' : ' on') + '" data-rtog="' + esc(s.domain) + '" data-rpath="' + esc(r.path)
                + '" data-en="' + (rOff ? '1' : '0') + '">' + esc(t(rOff ? 'rt_off' : 'rt_on')) + '</button>';
      backend += '<div class="rt' + (rOff ? ' is-off' : '') + '"><span class="rt-main ltr">' + pathHtml + ' → <code>' + esc(r.target) + '</code>'
              +  (/^h2c:\/\//.test(r.target) ? ' <span class="tag cdn">XHTTP / gRPC</span>' : '') + '</span>'
              +  '<span class="rt-ctl">' + lblInp + chk + tog + '</span></div>';
      // the x-ui inbound on that port and what does not fit between the two
      if (r.inbound){
        const ib = r.inbound;
        const what = '#' + ib.id + (ib.remark ? ' ' + ib.remark : '') + ' · ' + ib.net + ' · ' + ib.sec;
        backend += '<div class="sline">' + t('sni_ib', '<bdi dir="ltr">' + esc(what) + '</bdi>') + '</div>';
        for (const w of (r.warn || []))
          backend += '<div class="sline"><span class="tag warn">' + esc(t('rw_tag')) + '</span> '
                  +  esc(t(w, r.target.replace(/^\w+:\/\//, ''), ib.path || '-', r.path)) + '</div>';
      }
    }
    if (s.routes.some(r => (r.warn || []).length))
      notes += '<span class="tag warn">' + esc(t('rw_note')) + '</span>';
    // one status dot: red = certificate under 7 days, yellow = something to look at
    const days = s.expires ? Math.floor((Date.parse(s.expires) - Date.now()) / 864e5) : NaN;
    const rw = s.routes.some(r => (r.warn || []).length);
    let st = s.disabled ? 'bad' : 'ok';
    if (!s.disabled && (s.cert === 'pending' || s.cert === 'internal' || s.cert === 'certbot' || days < 21 || rw || !s.form_ok
        || (s.sni && !s.sni_fallback))) st = 'warn';
    if (!s.disabled && days < 7) st = 'bad';
    const meta = [];
    if (s.name) meta.push(esc(s.name));
    if (!isNaN(days)) meta.push(bd(t('days_left', days)));
    if (rw) meta.push(esc(t('sd_rw')));
    else if (s.routes.length) meta.push(bd(s.routes.length === 1 ? t('sd_route1') : t('sd_routes', s.routes.length)));
    if (!meta.length) meta.push('<bdi dir="ltr">' + esc(s.target || '') + '</bdi>');
    let be = s.target ? '<code>' + esc(s.target) + '</code>' : esc(t('sec_extra'));
    if (s.sni) be = esc(t('sni_cli'));
    const openLinks = [], inbLinks = [];
    const plbl = (s.path_label || '').trim();
    for (const p of s.paths){
      const ph = routeHref(scheme, s.domain, p);
      if (siteOpen){
        if (plbl){
          openLinks.push('<a class="sd-rt named" href="' + esc(ph) + '" target="_blank" rel="noopener" title="' + esc(ph) + '"><span>'
            + esc(plbl) + '</span>' + EXT_IC + '</a>');
        } else {
          openLinks.push('<a class="sd-rt ltr" href="' + esc(ph) + '" target="_blank" rel="noopener" title="' + esc(ph) + '"><span>'
            + esc(p) + '</span>' + EXT_IC + '</a>');
        }
      } else {
        if (plbl){
          inbLinks.push('<span class="sd-rt inb named" title="' + esc(p) + '"><span>' + esc(plbl) + '</span></span>');
        } else {
          inbLinks.push('<span class="sd-rt inb ltr" title="' + esc(p) + '"><span>' + esc(p) + '</span></span>');
        }
      }
    }
    for (const r of s.routes){
      const rh = routeHref(scheme, s.domain, r.path);
      const disp = r.path.replace(/\*+$/, '') || '/';
      const stg = shortTgt(r.target);
      const hasW = (r.warn || []).length > 0;
      const op = routeOpenable(r);
      const rOff = !!r.disabled;
      const rlbl = (r.label || '').trim();
      const rrw = (r.rewrite || '').trim();
      const rwTag = rrw ? '<i class="rw-b">↪ ' + esc(rrw) + '</i>' : '';
      const rwTip = rrw ? ' [rewrite → ' + rrw + ']' : '';
      if (op && !rOff && !s.disabled){
        if (rlbl){
          openLinks.push('<a class="sd-rt named' + (hasW ? ' warn' : '') + '" href="' + esc(rh) + '" target="_blank" rel="noopener" title="'
            + esc(rh + rwTip + ' → ' + r.target) + '"><span>' + esc(rlbl) + '</span>' + rwTag + EXT_IC + '</a>');
        } else {
          openLinks.push('<a class="sd-rt ltr' + (hasW ? ' warn' : '') + '" href="' + esc(rh) + '" target="_blank" rel="noopener" title="'
            + esc(rh + rwTip + ' → ' + r.target) + '"><span>' + esc(disp) + '</span>' + rwTag
            + (stg ? '<em>' + esc(stg) + '</em>' : '') + EXT_IC + '</a>');
        }
      } else {
        const offCls = rOff ? ' is-off' : '';
        const offTag = rOff ? '<em>' + esc(t('rt_off')) + '</em>' : '';
        if (rlbl){
          inbLinks.push('<span class="sd-rt inb named' + (hasW ? ' warn' : '') + offCls + '" title="'
            + esc(r.path + rwTip + ' → ' + r.target) + '"><span>' + esc(rlbl) + '</span>' + rwTag + offTag + '</span>');
        } else {
          inbLinks.push('<span class="sd-rt inb ltr' + (hasW ? ' warn' : '') + offCls + '" title="'
            + esc(r.path + rwTip + ' → ' + r.target) + '"><span>' + esc(disp) + '</span>' + rwTag
            + (rOff ? offTag : (stg ? '<em>' + esc(stg) + '</em>' : '')) + '</span>');
        }
      }
    }
    const rlinks = openLinks.concat(inbLinks);
    if (rlinks.length) be += '<span class="sd-rts">' + rlinks.join('') + '</span>';
    if (rw) be += '<span class="w">' + esc(t('sd_rw')) + '</span>';
    const cert = !isNaN(days) ? bd(t('days_left', days))
               : esc(t({pending: 'tag_pending', internal: 'tag_internal', xray: 'tag_xray', none: 'tag_none'}[s.cert] || '') || '—');
    const cdn = !!s.sni || s.routes.some(r => r.kind === 'ws' || r.kind === 'h2c' || /^h2c:\/\//.test(r.target));
    // 'Admin panel' tick = no buffering + unchecked https backend, for every route of the site.
    // CDN sites tick it for their streaming routes; only a site whose own target is a
    // backend (not a redirect / folder) is an actual panel.
    const panel = !!(s.insecure || s.nobuffer) && !/^(redirect:|\/)/.test(s.target || '');
    const tg = (s.disabled ? '<span class="tag bad">' + esc(t('tag_off')) + '</span>' : '')
             + (cdn ? '<span class="tag cdn">CDN</span>' : '') + (panel ? '<span class="tag">' + esc(t('sd_panel')) + '</span>' : '')
             + (!s.form_ok ? '<span class="tag warn">' + esc(t('tag_custom')) + '</span>' : '')
             + (cfBad && s.cert_via === 'cloudflare' ? '<span class="tag bad">' + esc(t('cf_tag_bad')) + '</span>' : '');
    if (s.disabled) notes = '<span class="tag bad">' + esc(t('tag_off')) + '</span>' + notes;
    if (cfBad && s.cert_via === 'cloudflare'){
      if (st === 'ok') st = 'warn';
      notes += '<span class="tag bad">' + esc(t('cf_tag_bad')) + '</span>';
    }
    ROWS.push({s, i, st, url, siteOpen: siteOpen && !s.disabled, notes, backend, meta: meta.join(' · '), be, cert, tg,
      ccls: days < 7 ? 'bad' : days < 21 ? 'warn' : '',
      warn: !s.disabled && (st === 'warn' || st === 'bad'),
      off: !!s.disabled,
      cdn: !!s.sni || s.routes.some(r => r.kind === 'ws' || r.kind === 'h2c' || /^h2c:\/\//.test(r.target)),
      panel,
      acts: (s.sni && sniIb.id ? '<button class="link" data-off="' + sniIb.id + '" data-port="' + esc(s.sni.split(':').pop()) + '">' + esc(t('rl_take')) + '</button>' : '')
          + '<button class="link' + (s.disabled ? ' go' : '') + '" data-stog="' + esc(s.domain) + '" data-en="' + (s.disabled ? '1' : '0') + '">' + esc(t(s.disabled ? 'act_enable' : 'act_disable')) + '</button>'
          + '<button class="link go" data-raw="' + esc(s.domain) + '">' + esc(t('config')) + '</button>'
          + '<button class="link" data-del="' + esc(s.domain) + '">' + esc(t('remove')) + '</button>'});
  });
  sdRender(dh);

  document.querySelectorAll('[data-del]').forEach(b => b.onclick = () => remove(b.dataset.del));
  document.querySelectorAll('#sites [data-off]').forEach(b => b.onclick = () => off443(b.dataset.off, b.dataset.port));
  document.querySelectorAll('[data-raw]').forEach(b => b.onclick = () => openRaw(b.dataset.raw));
  document.querySelectorAll('[data-cert]').forEach(b => b.onclick = () => toCaddy(b.dataset.cert));
  document.querySelectorAll('[data-renew]').forEach(b => b.onclick = () => renewCert(b.dataset.renew));
}

// Sites tab: one full-width list; a click opens the site and its form in a drawer.
// The frame is built once, so a refresh keeps the search text and the open form.
let SDQ_TYPED = false;
let SITE_SORT = localStorage.getItem('sc_site_sort') || 'custom';
let SITE_ORDER = [];
let SD_LAST_DH = '';

function sdSortedRows(){
  const arr = ROWS.slice();
  const orderMap = new Map(SITE_ORDER.map((d, idx) => [d, idx]));
  const certDays = r => (typeof r.s.cert === 'number' ? r.s.cert : 999999);
  if (SITE_SORT === 'custom'){
    arr.sort((a, b) => {
      const ia = orderMap.has(a.s.domain) ? orderMap.get(a.s.domain) : 999999;
      const ib = orderMap.has(b.s.domain) ? orderMap.get(b.s.domain) : 999999;
      if (ia !== ib) return ia - ib;
      return a.s.domain.localeCompare(b.s.domain);
    });
  } else if (SITE_SORT === 'active'){
    arr.sort((a, b) => (a.off === b.off ? a.s.domain.localeCompare(b.s.domain) : (a.off ? 1 : -1)));
  } else if (SITE_SORT === 'domain-asc'){
    arr.sort((a, b) => a.s.domain.localeCompare(b.s.domain));
  } else if (SITE_SORT === 'domain-desc'){
    arr.sort((a, b) => b.s.domain.localeCompare(a.s.domain));
  } else if (SITE_SORT === 'name-asc'){
    arr.sort((a, b) => (a.s.name || a.s.domain).localeCompare(b.s.name || b.s.domain));
  } else if (SITE_SORT === 'cert-asc'){
    arr.sort((a, b) => certDays(a) - certDays(b) || a.s.domain.localeCompare(b.s.domain));
  }
  return arr;
}

function sdRender(dh){
  if (typeof dh === 'string') SD_LAST_DH = dh;
  if (STATE && Array.isArray(STATE.site_order)) SITE_ORDER = STATE.site_order.slice();
  if (!$('#sites .sd')){
    // readonly until focused: browsers would otherwise fill a saved username in here
    $('#sites').innerHTML = '<div class="sd"><div class="sd-list glass"><div class="sd-bar">'
      + '<input type="search" id="sd-q" name="sd-filter" autocomplete="off" spellcheck="false" readonly>'
      + '<div class="sd-chips" id="sd-chips"></div>'
      + '<select id="sd-sort" class="sd-sort" aria-label="Sort sites">'
      + '<option value="custom">Sort: Custom (Drag)</option>'
      + '<option value="active">Sort: Active first</option>'
      + '<option value="domain-asc">Sort: Domain (A-Z)</option>'
      + '<option value="domain-desc">Sort: Domain (Z-A)</option>'
      + '<option value="name-asc">Sort: Name (A-Z)</option>'
      + '<option value="cert-asc">Sort: Cert expiry</option>'
      + '</select></div><div class="sd-th" id="sd-th"></div><div class="sd-items" id="sd-items"></div></div></div>'
      + '<div id="dlist-wrap"></div>';
    const q = $('#sd-q');
    q.onfocus = () => q.removeAttribute('readonly');
    q.onkeydown = () => { SDQ_TYPED = true; };
    q.oninput = () => { if (!SDQ_TYPED) q.value = ''; sdFilter(); };
    const sel = $('#sd-sort');
    sel.value = SITE_SORT;
    sel.onchange = () => {
      SITE_SORT = sel.value;
      localStorage.setItem('sc_site_sort', SITE_SORT);
      sdRender(SD_LAST_DH);
    };
  }
  if ($('#sd-sort')) $('#sd-sort').value = SITE_SORT;
  if (!SDQ_TYPED) $('#sd-q').value = '';
  $('#sd-q').placeholder = t('sd_search');
  $('#sd-q').setAttribute('aria-label', t('sd_search'));
  $('#sd-th').innerHTML = '<span></span><span></span><span>' + esc(t('th_domain')) + '</span><span>' + esc(t('th_backend')) + '</span><span>'
    + esc(t('as_cert')) + '</span><span>' + esc(t('th_notes')) + '</span><span></span>';
  const c = {all: ROWS.length};
  for (const k of ['warn', 'cdn', 'panel', 'off']) c[k] = ROWS.filter(r => r[k]).length;
  if (FILT !== 'all' && !c[FILT]) FILT = 'all';
  $('#sd-chips').innerHTML = ['all', 'warn', 'cdn', 'panel', 'off'].filter(k => k === 'all' || c[k]).map(k =>
    '<button type="button" data-f="' + k + '"' + (FILT === k ? ' class="on"' : '') + '>' + esc(t('sd_' + k)) + '<i>' + c[k] + '</i></button>').join('');
  document.querySelectorAll('#sd-chips [data-f]').forEach(b => b.onclick = () => {
    FILT = b.dataset.f;
    document.querySelectorAll('#sd-chips [data-f]').forEach(x => x.classList.toggle('on', x === b));
    sdFilter();
  });
  const chev = '<svg class="chev" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M9 6l6 6-6 6"/></svg>';
  const extIc = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14 5h5v5"/><path d="M10 14L19 5"/><path d="M19 14v4a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1h4"/></svg>';
  const gripIc = '<svg width="12" height="12" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true"><circle cx="5.5" cy="3.5" r="1.2"/><circle cx="10.5" cy="3.5" r="1.2"/><circle cx="5.5" cy="8" r="1.2"/><circle cx="10.5" cy="8" r="1.2"/><circle cx="5.5" cy="12.5" r="1.2"/><circle cx="10.5" cy="12.5" r="1.2"/></svg>';
  const ordered = sdSortedRows();
  $('#sd-items').innerHTML = ordered.map(r =>
    '<div class="sd-it' + (r.off ? ' is-off' : '') + '" role="button" tabindex="0" draggable="true" data-sel="' + r.i + '" data-dom="' + esc(r.s.domain) + '">'
    + '<span class="sd-drag" title="Drag to reorder">' + gripIc + '</span>'
    + '<span class="sdot ' + r.st + '"></span>'
    + '<span class="c-dom"><span class="dom-row"><b>' + esc(r.s.name || r.s.domain) + '</b>'
    + (r.siteOpen ? '<a class="sd-open" href="' + esc(r.url) + '" target="_blank" rel="noopener" title="' + esc(r.url) + '" aria-label="' + esc(r.url) + '">' + extIc + '</a>' : '')
    + '</span>'
    + (r.s.name ? '<small class="ltr">' + esc(r.s.domain) + '</small>' : '') + '</span>'
    + '<span class="c-be">' + r.be + '</span><span class="c-cert ' + r.ccls + '">' + r.cert + '</span>'
    + '<span class="c-tags">' + r.tg + '</span>' + chev + '</div>').join('')
    + '<div class="sd-none" id="sd-none" hidden>' + esc(t('sd_none')) + '</div>';

  let dragDom = null;
  document.querySelectorAll('#sd-items [data-sel]').forEach(b => {
    const openRow = () => {
      const s = SITES[+b.dataset.sel];
      if (s && !(EDITING && EDITING.domain === s.domain)) startEdit(s);
    };
    b.onclick = e => { if (!e.target.closest('a,button,.sd-drag')) openRow(); };
    b.onkeydown = e => { if ((e.key === 'Enter' || e.key === ' ') && !e.target.closest('a,button')){ e.preventDefault(); openRow(); } };
    b.ondragstart = e => {
      dragDom = b.dataset.dom;
      b.classList.add('dragging');
      if (e.dataTransfer){ e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', dragDom); }
    };
    b.ondragend = () => {
      dragDom = null;
      document.querySelectorAll('#sd-items .sd-it').forEach(x => x.classList.remove('dragging', 'drop-above', 'drop-below'));
    };
    b.ondragover = e => {
      if (!dragDom || dragDom === b.dataset.dom) return;
      e.preventDefault();
      const rect = b.getBoundingClientRect();
      const above = (e.clientY - rect.top) < rect.height / 2;
      b.classList.toggle('drop-above', above);
      b.classList.toggle('drop-below', !above);
    };
    b.ondragleave = () => {
      b.classList.remove('drop-above', 'drop-below');
    };
    b.ondrop = async e => {
      e.preventDefault();
      const targetDom = b.dataset.dom;
      const above = b.classList.contains('drop-above');
      b.classList.remove('drop-above', 'drop-below');
      if (!dragDom || dragDom === targetDom) return;
      const current = sdSortedRows().map(x => x.s.domain);
      const fromIdx = current.indexOf(dragDom);
      if (fromIdx < 0) return;
      current.splice(fromIdx, 1);
      let toIdx = current.indexOf(targetDom);
      if (toIdx < 0) return;
      if (!above) toIdx += 1;
      current.splice(toIdx, 0, dragDom);
      SITE_ORDER = current;
      if (STATE) STATE.site_order = current.slice();
      SITE_SORT = 'custom';
      localStorage.setItem('sc_site_sort', 'custom');
      sdRender(SD_LAST_DH);
      await api('api/site-order', {order: current});
    };
  });
  $('#dlist-wrap').innerHTML = SD_LAST_DH;
  sdFilter();
  sdPaint();
}
function sdFilter(){
  const q = ($('#sd-q').value || '').trim().toLowerCase();
  let any = false;
  document.querySelectorAll('#sd-items [data-sel]').forEach(b => {
    const r = ROWS[+b.dataset.sel];
    const hay = (r.s.domain + ' ' + (r.s.name || '') + ' ' + (r.s.path_label || '') + ' ' + (r.s.target || '') + ' ' + r.s.routes.map(x => x.path + ' ' + x.target + ' ' + (x.label || '')).join(' ')).toLowerCase();
    b.hidden = !((FILT === 'all' || r[FILT]) && (!q || hay.includes(q)));
    if (!b.hidden) any = true;
  });
  $('#sd-none').hidden = any;
}
function sdPaint(){
  const r = ROWS.find(x => x.s.domain === SEL);
  document.querySelectorAll('#sd-items [data-sel]').forEach(b => b.classList.toggle('on', !!r && +b.dataset.sel === r.i));
  if (!r){ $('#sd-dbar').innerHTML = ''; $('#sd-head').innerHTML = ''; return; }
  $('#sd-dbar').innerHTML = '<span class="sdot ' + r.st + '"></span><div id="sd-dtitle">'
    + (r.s.name ? '<div class="sname">' + esc(r.s.name) + '</div>' : '')
    + '<div class="dom">' + (r.siteOpen
      ? '<a class="ltr" href="' + esc(r.url) + '" target="_blank" rel="noopener">' + esc(r.s.domain) + '</a>'
      : '<span class="ltr">' + esc(r.s.domain) + '</span>') + '</div></div>'
    + '<span class="grow"></span><div class="acts">' + r.acts
    + '<button type="button" class="link" id="sd-close">' + esc(t('close')) + '</button></div>';
  $('#sd-head').innerHTML = '<div class="sd-h glass' + (r.off ? ' is-off' : '') + '"><div class="sd-tags">' + r.notes + '</div><div class="sd-flow">' + r.backend + '</div></div>';
  for (const h of [$('#sd-dbar'), $('#sd-head')]){
    h.querySelectorAll('[data-del]').forEach(b => b.onclick = () => remove(b.dataset.del));
    h.querySelectorAll('[data-stog]').forEach(b => b.onclick = () => toggleSite(b.dataset.stog, b.dataset.en === '1'));
    h.querySelectorAll('[data-rtog]').forEach(b => b.onclick = () => toggleRoute(b.dataset.rtog, b.dataset.rpath, b.dataset.en === '1'));
    h.querySelectorAll('[data-off]').forEach(b => b.onclick = () => off443(b.dataset.off, b.dataset.port));
    h.querySelectorAll('[data-raw]').forEach(b => b.onclick = () => openRaw(b.dataset.raw));
    h.querySelectorAll('[data-cert]').forEach(b => b.onclick = () => toCaddy(b.dataset.cert));
    h.querySelectorAll('[data-renew]').forEach(b => b.onclick = () => renewCert(b.dataset.renew));
    h.querySelectorAll('.rt-chk input').forEach(inp => inp.onchange = () => {
      const lbl = inp.closest('.rt-chk');
      setRouteRole(lbl.dataset.rdom, lbl.dataset.rpath, inp.checked);
    });
    h.querySelectorAll('.rt-lbl').forEach(inp => {
      inp.dataset.orig = inp.value.trim();
      const saveLbl = () => {
        const v = inp.value.trim();
        if (v === inp.dataset.orig) return;
        inp.dataset.orig = v;
        const chk = [...h.querySelectorAll('.rt-chk')].find(c => c.dataset.rpath === inp.dataset.rpath);
        const op = chk ? chk.querySelector('input').checked : true;
        setRouteRole(inp.dataset.rdom, inp.dataset.rpath, op, v);
      };
      inp.onblur = saveLbl;
      inp.onkeydown = e => { if (e.key === 'Enter'){ e.preventDefault(); inp.blur(); } };
    });
  }
  $('#sd-close').onclick = sdClose;
}
async function toggleSite(domain, enabled){
  if (busy) return;
  busy = true;
  try {
    const r = await api('api/site-toggle', {domain, enabled});
    if (!r.ok){ toast(r.out || t('toast_failed'), true); return; }
    toast(t(enabled ? 'toast_enabled' : 'toast_disabled'));
    await load();
  } finally { busy = false; }
}
async function toggleRoute(domain, rpath, enabled){
  if (busy) return;
  busy = true;
  try {
    const r = await api('api/route-toggle', {domain, path: rpath, enabled});
    if (!r.ok){ toast(r.out || t('toast_failed'), true); return; }
    toast(t(enabled ? 'toast_enabled' : 'toast_disabled'));
    await load();
  } finally { busy = false; }
}
async function setRouteRole(domain, rpath, openable, label){
  if (busy) return;
  const body = {domain, path: rpath, openable};
  if (typeof label === 'string') body.label = label;
  const r = await api('api/route-role', body);
  if (!r.ok){ toast(r.out || t('toast_failed'), true); return; }
  // sync the open edit form if present
  if (EDITING && EDITING.domain === domain){
    if (!rpath){
      $('#f-path-open').checked = openable;
      const pl = $('#f-path-lbl');
      if (pl && typeof label === 'string') pl.value = label;
    } else {
      for (const row of document.querySelectorAll('#routes .route')){
        if (normPath(row.querySelector('.r-path').value) === normPath(rpath)){
          const inp = row.querySelector('.r-role input');
          if (inp) inp.checked = openable;
          const li = row.querySelector('.r-lbl');
          if (li && typeof label === 'string') li.value = label;
          row.dataset.roleManual = '1';
        }
      }
    }
  }
  if (STATE && STATE.sites){
    const site = STATE.sites.find(x => x.domain === domain);
    if (site){
      if (!rpath){
        site.path_open = openable;
        if (typeof label === 'string') site.path_label = label;
      } else {
        const rt = site.routes.find(x => x.path === rpath);
        if (rt){
          rt.openable = openable;
          if (typeof label === 'string') rt.label = label;
        }
      }
    }
    renderState(STATE);
  }
}
function sdClose(){ if (!busy){ SEL = null; stopEdit(); } }
$('#sd-scrim').onclick = sdClose;
document.addEventListener('keydown', e => {
  if (e.key === 'Escape' && document.documentElement.classList.contains('sdopen') && !$('#raw').open) sdClose();
});

// Where each certificate and key sit on disk, ready to paste into x-ui, Xray
// or any other program that serves TLS itself on the same domain.
function renderCerts(sites){
  const withFile = sites.filter(s => s.cert_file);
  const rest = sites.filter(s => !s.cert_file && (s.cert === 'pending' || s.cert === 'auto'));
  if (!withFile.length && !rest.length){
    $('#certs').innerHTML = '<div class="empty glass card">' + esc(t('certs_none')) + '</div>';
    return;
  }
  const row = (lbl, path) =>
    '<div class="cpath"><span class="lbl">' + esc(lbl) + '</span>'
    + '<code class="ltr">' + esc(path) + '</code>'
    + '<button type="button" class="link go" data-copy="' + esc(path) + '">' + esc(t('copy')) + '</button></div>';
  let h = '<div class="note info">' + t('certs_note') + '</div><div class="slist">';
  const cf = (STATE && STATE.cloudflare) || {};
  const cfReady = cf.token;
  // how Caddy proves the domain, and a button to switch it
  const via = s => {
    if (s.cert === 'certbot') return '';
    const on = s.cert_via === 'cloudflare';
    let x = '<span class="tag' + (on ? ' cdn' : '') + '">' + esc(t(on ? 'via_cf' : 'via_http')) + '</span>';
    if (on) x += '<button type="button" class="link go" data-via="http" data-dom="' + esc(s.domain) + '">' + esc(t('use_http')) + '</button>';
    else if (cfReady) x += '<button type="button" class="link go" data-via="cloudflare" data-dom="' + esc(s.domain) + '">' + esc(t('use_cf')) + '</button>';
    return '<div class="acts2">' + x + '</div>';
  };
  for (const s of withFile)
    h += '<div class="cert-card glass">'
      +  '<div class="chead"><span class="dom ltr">' + esc(s.domain) + '</span>' + certTag(s) + '</div>'
      +  row(t('cert_file'), s.cert_file) + row(t('key_file'), s.key_file)
      +  via(s) + '</div>';
  for (const s of rest)
    h += '<div class="cert-card glass"><div class="chead"><span class="dom ltr">' + esc(s.domain) + '</span>'
      +  '<span class="tag warn">' + esc(t('tag_pending')) + '</span></div>'
      +  '<p class="sec-d">' + esc(t(s.cert_via === 'cloudflare' ? 'certs_pending_cf' : cfReady ? 'certs_pending' : 'certs_pending_nocf')) + '</p>'
      +  via(s) + '</div>';
  $('#certs').innerHTML = h + '</div>';
  document.querySelectorAll('#certs [data-copy]').forEach(b => b.onclick = () => copyText(b.dataset.copy));
  document.querySelectorAll('#certs [data-renew]').forEach(b => b.onclick = () => renewCert(b.dataset.renew));
  document.querySelectorAll('#certs [data-cert]').forEach(b => b.onclick = () => toCaddy(b.dataset.cert));
  document.querySelectorAll('#certs [data-via]').forEach(b => b.onclick = () => certVia(b.dataset.dom, b.dataset.via));
}

async function certVia(domain, to){
  if (busy) return;
  if (!confirm(t(to === 'cloudflare' ? 'confirm_use_cf' : 'confirm_use_http', domain))) return;
  busy = true;
  toast(t('working'));
  const r = await api('api/cert', {domain, to});
  busy = false;
  toast(r.ok ? t('done_ok') : t('toast_failed'), !r.ok);
  show('SSL ' + domain, r.out, !r.ok);
  refresh();
}

// ---------------------------------------------------------------- Cloudflare settings
function renderCf(cf){
  cf = cf || {};
  const tag = (good, txt) => '<span class="tag ' + (good ? 'ok' : 'warn') + '">' + esc(txt) + '</span>';
  $('#cf-state').innerHTML = (cf.token && cf.valid === false ? '<span class="tag bad">' + esc(t('cf_bad_token', cf.hint)) + '</span>'
                           : tag(cf.token, !cf.token ? t('cf_no_token') : cf.valid ? t('cf_ok_token', cf.hint) : t('cf_has_token', cf.hint)))
                           + tag(cf.module, t(cf.module ? 'cf_has_module' : 'cf_no_module'));
  $('#cf-module').hidden = !cf.token || !!cf.module;
  $('#cf-clear').hidden = !cf.token;
}
$('#cf-save').onclick = async () => {
  const token = $('#cf-token').value.trim();
  if (!token){ $('#cf-token').focus(); return; }
  if (busy) return;
  busy = true; toast(t('working'));
  const r = await api('api/cloudflare', {action: 'token', token});
  busy = false;
  if (!r.ok){ toast(r.out || t('toast_failed'), true); show(t('cf_title'), r.out, true); return; }
  $('#cf-token').value = '';
  show(t('cf_title'), t('cf_saved', (r.zones || []).join(', ') || '-'));
  [3, 8, 15].forEach(sec => setTimeout(refresh, sec * 1000));
};
$('#cf-module').onclick = async () => {
  if (busy || !confirm(t('confirm_cf_module'))) return;
  const r = await api('api/cloudflare', {action: 'module'});
  if (!r.ok){ toast(r.out || t('toast_failed'), true); return; }
  show(t('cf_title'), t('cf_module_started'));
  [20, 45, 75, 110, 160].forEach(sec => setTimeout(refresh, sec * 1000));
};
$('#cf-clear').onclick = async () => {
  if (busy || !confirm(t('confirm_cf_clear'))) return;
  const r = await api('api/cloudflare', {action: 'clear'});
  show(t('cf_title'), r.out, !r.ok);
  refresh();
};

async function copyText(s){
  try { await navigator.clipboard.writeText(s); }
  catch(_){
    // plain-http panels have no clipboard API: fall back to a hidden textarea
    const ta = document.createElement('textarea');
    ta.value = s; ta.style.position = 'fixed'; ta.style.opacity = '0';
    document.body.appendChild(ta); ta.select();
    try { document.execCommand('copy'); } catch(_) {}
    ta.remove();
  }
  toast(t('copied'));
}

function renderTiles(d){
  const now = Date.now(), soon = 21 * 864e5;
  let certs = 0, expiring = 0;
  for (const s of d.sites){
    if (!s.expires) continue;
    certs++;
    const ts = Date.parse(s.expires);
    if (!isNaN(ts) && ts - now < soon) expiring++;
  }
  const unmanaged = (d.caddyfile || []).filter(b => b.importable).length;
  $('#t-sites').textContent = d.sites.length;
  $('#t-certs').textContent = certs;
  $('#t-exp').textContent = expiring;
  $('#t-exp-tile').className = 'tile glass' + (expiring ? ' warn' : '');
  $('#t-cf').textContent = unmanaged;
  $('#t-cf-tile').className = 'tile glass' + (unmanaged ? ' warn' : '');
  renderOverview(d);
}

// the dashboard: what needs attention first, from data the page already has
function renderOverview(d){
  const now = Date.now();
  const certs = d.sites.filter(s => s.expires && !isNaN(Date.parse(s.expires)))
    .map(s => ({s, days: Math.floor((Date.parse(s.expires) - now) / 864e5)}))
    .sort((a, b) => a.days - b.days).slice(0, 6);
  $('#ov-certs').innerHTML = certs.length ? certs.map(c => {
    const cls = c.days < 7 ? 'bad' : c.days < 21 ? 'warn' : '';
    const w = Math.max(3, Math.min(100, Math.round(c.days / 90 * 100)));
    return '<div class="ovr"><span class="nm ltr" title="' + esc(c.s.expires) + '">' + esc(c.s.domain) + '</span>'
         + '<span class="dbar"><i class="' + cls + '" style="width:' + w + '%"></i></span>'
         + '<span class="v">' + bd(t('days_left', c.days)) + '</span></div>';
  }).join('') : '<div class="empty">' + esc(t('ov_none')) + '</div>';

  const p = d.ports || {};
  const own = x => x ? '<span class="ltr">' + esc(x) + '</span>' : esc(t('ov_free'));
  const rows = [
    [d.caddy_running ? 'up' : 'down', 'Caddy', esc(t(d.caddy_running ? 'caddy_running' : 'caddy_down'))],
    [p['443'] ? 'up' : '', t('ov_p443'), own(p['443'])],
    [p['80'] ? 'up' : '', t('ov_p80'), own(p['80'])]
  ];
  if (d.front) rows.push(['up', t('ov_front'), '<span class="ltr">' + esc(d.front.name) + ' → 127.0.0.1:' + esc(d.front.port) + '</span>']);
  if ((d.direct || []).length) rows.push(['up', t('ov_direct'), esc(String(d.direct.length))]);
  rows.push([d.xui ? 'up' : '', 'x-ui', esc(t(d.xui ? 'ov_found' : 'ov_nf'))]);
  $('#ov-svc').innerHTML = rows.map(r => '<div class="svc"><span class="dot ' + r[0] + '"></span><span class="k">' + bd(r[1])
    + '</span><span class="val">' + r[2] + '</span></div>').join('');
  renderOvLog();
}
function renderOvLog(){
  const box = $('#ov-log');
  if (!box) return;
  if (!LOG || !LOG.length){ box.innerHTML = '<div class="empty">' + esc(t('log_empty')) + '</div>'; return; }
  const fmt = new Intl.DateTimeFormat(LANG === 'fa' ? 'fa-IR' : 'en-GB', {month:'short', day:'numeric', hour:'2-digit', minute:'2-digit'});
  box.innerHTML = LOG.slice(0, 5).map(e => {
    const tgt = actTarget(e.cmd);
    return '<div class="lgr"><span class="dot ' + (e.ok ? 'up' : 'down') + '"></span>'
         + '<span class="when">' + esc(fmt.format(new Date(e.ts * 1000))) + '</span>'
         + '<span class="what"><b>' + esc(actLabel(e.cmd)) + '</b>' + (tgt ? ' <span class="ltr">' + esc(tgt) + '</span>' : '') + '</span>'
         + '<span class="tag">' + esc(t(e.src === 'panel' ? 'src_panel' : 'src_cli')) + '</span></div>';
  }).join('');
}

function renderCaddyfile(blocks){
  const importable = blocks.filter(b => b.importable).length;
  $('#tab-btn-caddyfile').hidden = !blocks.length;
  $('#b-cf').textContent = importable || blocks.length;
  $('#b-cf').className = 'badge' + (importable ? ' warn' : '');
  if (!blocks.length){
    if (TAB === 'caddyfile') setTab('sites');
    return;
  }
  const open = new Set([...document.querySelectorAll('#cf-list details[open]')].map(x => x.dataset.k));
  let h = '';
  for (const b of blocks){
    const k = b.start + '-' + b.end;
    const act = b.importable
      ? '<button type="button" class="link go" data-imp="' + esc(b.domain) + '">' + esc(t('import')) + '</button>'
      : b.duplicate
      ? '<span class="tag warn">' + esc(t('dup_tag')) + '</span>'
        + '<button type="button" class="link go" data-rep="' + esc(b.domain) + '">' + esc(t('dup_keep')) + '</button>'
      : '<span class="tag">' + esc(t(b.reason)) + '</span>';
    h += '<details class="blk" data-k="' + k + '"' + (open.has(k) ? ' open' : '') + '>'
      +  '<summary><span class="grow"><b class="ltr">' + esc(b.header) + '</b>'
      +  ' <span class="sub">' + esc(t('lines')) + ' <span class="ltr">' + b.start + '–' + b.end + '</span></span></span>'
      +  act + '</summary><pre>' + esc(b.text) + '</pre></details>';
  }
  $('#cf-list').innerHTML = h;
  const all = blocks.filter(b => b.importable).map(b => b.domain);
  $('#btn-import-all').hidden = all.length < 2;
  $('#btn-import-all').onclick = () => importSites(all);
  document.querySelectorAll('[data-imp]').forEach(btn => {
    btn.onclick = e => { e.preventDefault(); importSites([btn.dataset.imp]); };
  });
  document.querySelectorAll('[data-rep]').forEach(btn => {
    btn.onclick = e => { e.preventDefault(); importSites([btn.dataset.rep], true); };
  });
}

// ---------------------------------------------------------------- actions
async function remove(domain){
  if (busy) return;
  if (!confirm(t('confirm_remove', domain))) return;
  busy = true;
  const r = await api('api/del', {domain, purge_cert:false});
  busy = false;
  toast(r.ok ? t('removed', domain) : t('remove_failed', domain), !r.ok);
  show(t('remove') + ' ' + domain, r.out, !r.ok);
  if (SEL === domain) SEL = null;
  if (EDITING && EDITING.domain === domain) stopEdit();
  refresh();
}

async function importSites(domains, replace){
  if (busy) return;
  if (!confirm(t(replace ? 'confirm_dup' : 'confirm_import', domains.join(', ')))) return;
  busy = true;
  const r = await api('api/import', {domains, replace: !!replace});
  busy = false;
  toast(r.ok ? t('imported_n', domains.length) : t('import_failed'), !r.ok);
  show(t('import'), r.out, !r.ok);
  refresh();
}

async function toCaddy(domain){
  if (busy) return;
  if (!confirm(t('confirm_to_caddy', domain))) return;
  busy = true;
  toast(t('working'));
  const r = await api('api/cert', {domain});
  busy = false;
  toast(r.ok ? t('to_caddy_done', domain) : t('toast_failed'), !r.ok);
  show('SSL ' + domain, r.out, !r.ok);
  refresh();
}

// ---------------------------------------------------------------- reality
var RL = null;   // var: applyLang() may run before this line
async function loadReality(){
  RL = await api('api/reality');
  renderReality();
}
function renderReality(){
  const d = RL;
  if (!d) return;
  $('#rl-sync').hidden = !(d.xui && d.front);
  $('#rl-sni').hidden = !(d.xui && !d.front && d.can_enable);
  $('#rl-off-row').hidden = d.router !== 'caddy';
  const note = $('#rl-note');
  if (!d.xui){ $('#reality').innerHTML = '<div class="empty glass card">' + esc(t('rl_noxui')) + '</div>'; note.hidden = true; return; }
  if (!d.front){ note.innerHTML = esc(t('rl_nofront')); note.hidden = !!d.can_enable; }
  else {
    note.innerHTML = esc(t(d.in_sync ? 'rl_synced' : 'rl_pending')) + ' '
                   + esc(t(d.router === 'caddy' ? 'rl_router_caddy' : 'rl_router_dnsguard'));
    note.hidden = false;
  }
  if (!d.inbounds || !d.inbounds.length){
    $('#reality').innerHTML = '<div class="empty glass card">' + esc(t('rl_none')) + '</div>';
    return;
  }
  let h = '<div class="slist">';
  for (const ib of d.inbounds){
    let st;
    if (!d.front)        st = '<span class="tag">' + esc(t('rl_off')) + '</span>';
    else if (ib.on443)   st = '<span class="tag ok">' + esc(t('rl_on')) + '</span>';
    else if (ib.local)   st = '<span class="tag warn">' + esc(t('rl_wait')) + '</span>';
    else                 st = '<span class="tag warn">' + esc(t('rl_off')) + '</span> <span class="tag">' + esc(t('rl_public')) + '</span>';
    if (!ib.enable) st += ' <span class="tag">off</span>';
    const links = ib.links.length ? ib.links.map(l => '<code>' + esc(l) + '</code>').join(' ') : esc(t('rl_nolinks'));
    h += '<div class="site glass">'
      +  '<div><span class="lbl">#' + ib.id + '</span><div class="dom">' + esc(ib.remark) + '</div>'
      +  '<div class="rt">' + ib.names.map(n => '<code>' + esc(n) + '</code>').join(' ') + '</div></div>'
      +  '<div><span class="lbl">' + esc(t('rl_port')) + '</span><code>' + esc((ib.listen || '*') + ':' + ib.port) + '</code></div>'
      +  '<div><span class="lbl">' + esc(t('rl_links')) + '</span>' + links + '<div style="margin-top:6px">' + st + '</div></div>'
      +  '<div class="acts">' + (d.front && !ib.local && ib.names.length
           ? '<button class="link go" data-rl="' + ib.id + '">' + esc(t('rl_put')) + '</button>' : '')
      +  (d.front && ib.on443 ? '<button class="link" data-off="' + ib.id + '" data-port="' + esc(String(ib.port)) + '">' + esc(t('rl_take')) + '</button>' : '') + '</div>'
      +  '</div>';
  }
  $('#reality').innerHTML = h + '</div>';
  document.querySelectorAll('#reality [data-off]').forEach(b => b.onclick = () => off443(b.dataset.off, b.dataset.port));
  document.querySelectorAll('[data-rl]').forEach(b => b.onclick = async () => {
    if (busy || !confirm(t('rl_confirm', b.dataset.rl))) return;
    busy = true;
    let r;
    try {
      r = await api('api/reality', {action: 'on443', id: +b.dataset.rl});
    } catch (err) {
      await new Promise(res => setTimeout(res, 2500));
      r = {ok: true, out: 'Applied on :443 (proxy reloaded)'};
    } finally {
      busy = false;
    }
    toast(r.ok ? t('rl_on') : t('toast_failed'), !r.ok);
    show(t('rl_put') + ' #' + b.dataset.rl, r.out);
    loadReality();
  });
}
// the way back from :443 - off the router, own port again, links + fallback undone
async function off443(id, port){
  if (busy || !confirm(t('rl_take_confirm', '#' + id, port || '?'))) return;
  busy = true;
  let r;
  try { r = await api('api/reality', {action: 'off443', id: +id}); } catch (e) { r = {ok: false, out: String(e)}; }
  busy = false;
  toast(r.ok ? t('rl_take') + ' #' + id : t('toast_failed'), !r.ok);
  show(t('rl_take') + ' #' + id, r.out);
  refresh();
  if (typeof loadReality === 'function') loadReality();
}
// Caddy restarts in the middle, so this runs detached; poll until it reports
async function sniSwitch(action){
  if (busy || !confirm(t(action === 'enable' ? 'rl_sni_confirm' : 'rl_sni_offconfirm'))) return;
  busy = true;
  const r = await api('api/sni', {action});
  if (!r.ok){ busy = false; toast(r.out || t('toast_failed'), true); return; }
  $('#rl-sni-state').textContent = t('rl_sni_working');
  toast(t('rl_sni_working'));
  let n = 0;
  const poll = async () => {
    n++;
    try { RL = await api('api/reality'); } catch (_) {}
    const done = RL && (action === 'enable' ? RL.router === 'caddy' : RL.router !== 'caddy');
    if (done || n > 40){ busy = false; $('#rl-sni-state').textContent = ''; renderReality(); refresh(); return; }
    setTimeout(poll, 5000);
  };
  setTimeout(poll, 8000);
}
$('#rl-sni-on').onclick = () => sniSwitch('enable');
$('#rl-sni-off').onclick = () => sniSwitch('disable');

$('#rl-sync').onclick = async () => {
  if (busy) return;
  busy = true; $('#rl-sync').disabled = true;
  let r;
  try {
    r = await api('api/reality', {action: 'sync'});
  } catch (err) {
    await new Promise(res => setTimeout(res, 2500));
    r = {ok: true, out: 'Synced (proxy reloaded)'};
  } finally {
    busy = false; $('#rl-sync').disabled = false;
  }
  toast(r.ok ? t('rl_synced') : t('toast_failed'), !r.ok);
  show(t('rl_sync'), r.out);
  loadReality();
};

// ---------------------------------------------------------------- what's new
// The changes block of the script: the installed version's last two entries in
// the Update card, what an available update brings, and once after an update
// a short note (remembered per browser).
var NEXT = null;
function newsLines(e){ return ((e[LANG] && e[LANG].length) ? e[LANG] : (e.en || [])).map(x => '<li>' + escXml(x) + '</li>').join(''); }
function newsHtml(list){
  return (list || []).map(e => '<div class="news"><div class="news-h"><bdi>v' + escXml(e.v) + '</bdi><span class="d">'
    + escXml(e.date) + '</span></div><ul>' + newsLines(e) + '</ul></div>').join('');
}
function renderNews(){
  const cur = (STATE && STATE.changes) || [];
  $('#up-news').innerHTML = (NEXT && NEXT.length ? '<div class="news-t">' + escXml(t('up_next')) + '</div>' + newsHtml(NEXT) : '')
    + (cur.length ? '<div class="news-t">' + escXml(t('up_recent')) + '</div>' + newsHtml(cur) : '');
  if ($('#news-dlg').open && cur[0]){
    $('#news-title').textContent = t('news_title', cur[0].v);
    $('#news-body').innerHTML = '<div class="news"><ul>' + newsLines(cur[0]) + '</ul></div>';
  }
}
function newsKey(c){ return c ? c.v + '|' + (c.en || []).join('\n') : ''; }
function maybeShowNews(d){
  const c = (d.changes || [])[0];
  if (!c || c.v !== d.version || document.querySelector('dialog[open]')) return;
  const key = newsKey(c);
  let seen = '';
  try { seen = localStorage.getItem('sc-news-seen') || ''; } catch(_) {}
  if (seen === key) return;
  $('#news-dlg').showModal();
  renderNews();
}
$('#news-dlg').addEventListener('close', () => {
  const c = ((STATE && STATE.changes) || [])[0];
  try { if (c) localStorage.setItem('sc-news-seen', newsKey(c)); } catch(_) {}
});
$('#news-ok').onclick = () => $('#news-dlg').close();

// ---------------------------------------------------------------- update
$('#up-check').onclick = async () => {
  $('#up-check').disabled = true;
  $('#up-state').textContent = t('up_checking');
  const r = await api('api/update-check');
  $('#up-check').disabled = false;
  if (!r.ok){ $('#up-state').textContent = r.out || t('toast_failed'); $('#up-go').hidden = true; return; }
  $('#up-state').textContent = r.available
    ? t('up_avail', r.installed, r.latest, r.installed_build, r.latest_build)
    : t('up_none', r.installed, r.installed_build);
  $('#up-go').hidden = !r.available;
  NEXT = r.available ? (r.news || []) : null;
  renderNews();
};
$('#up-go').onclick = async () => {
  if (busy || !confirm(t('up_confirm'))) return;
  busy = true;
  $('#up-go').disabled = $('#up-check').disabled = true;
  const r = await api('api/update', {});
  if (!r.ok){
    busy = false; $('#up-go').disabled = $('#up-check').disabled = false;
    toast(r.out || t('toast_failed'), true); return;
  }
  $('#up-state').textContent = t('up_started');
  toast(t('up_started'));
  // the panel goes away while it is replaced; come back once it answers again
  let tries = 0;
  const back = async () => {
    tries++;
    try { const x = await fetch('api/log', {cache: 'no-store'}); if (x.ok && tries > 2) return location.reload(); } catch (_) {}
    if (tries < 40) setTimeout(back, 3000); else location.reload();
  };
  setTimeout(back, 6000);
};

async function renewCert(domain){
  if (busy) return;
  if (!confirm(t('confirm_renew', domain))) return;
  const r = await api('api/renew', {domain});
  if (!r.ok){ toast(r.out || t('toast_failed'), true); return; }
  toast(t('renew_started', domain));
  show(t('renew') + ' ' + domain, t('renew_started', domain));
  // Caddy restarts in the middle, so poll for the outcome a few times
  [8, 20, 40, 75, 110].forEach(sec => setTimeout(refresh, sec * 1000));
}

// ---------------------------------------------------------------- routes
// A route row is: path -> backend, plus a ticked type. "XHTTP / gRPC" stores
// the backend as h2c://host:port, which is what Caddy needs for those; the
// other two are the same proxy and only the label is remembered.
const ROUTE_KINDS = ['web', 'ws', 'h2c'];
let ROUTE_N = 0;
function routeKind(row){ return (row.querySelector('.r-kind input:checked') || {}).value || 'web'; }
function routeRole(row){ return !!(row.querySelector('.r-role input') || {}).checked; }
function routeTexts(row){
  const k = routeKind(row);
  row.querySelectorAll('.r-kind span').forEach((e, i) => e.textContent = t('rk_' + ROUTE_KINDS[i]));
  const rs = row.querySelector('.r-role span');
  if (rs) rs.textContent = t('rr_open');
  const rl = row.querySelector('.r-lbl');
  if (rl) rl.placeholder = t('rr_name');
  row.querySelector('.r-path').placeholder = {web: '/sub/', ws: '/gaming', h2c: '/k8Jq2xVt'}[k];
  row.querySelector('.r-target').placeholder = {web: '2096', ws: '3305', h2c: '3103'}[k];
  row.querySelector('.r-help').innerHTML = t('rh_' + k);
}
function syncRoutes(){ $('#routes-empty').hidden = !!document.querySelector('#routes .route'); }

// "/gaming" -> "/gaming*", "sub/" -> "/sub/*": a route covers everything under
// its path, which XHTTP and gRPC (sub-paths per stream) need and WS is fine with
function normPath(p){
  p = (p || '').trim();
  if (!p) return '';
  if (!p.startsWith('/')) p = '/' + p;
  if (!p.includes('*')) p += '*';
  return p;
}

function addRouteRow(path, target, kind, openable, label, rewrite){
  target = target || '';
  if (/^h2c:\/\//.test(target)){ kind = 'h2c'; target = target.slice(6).replace(/^127\.0\.0\.1:(\d+)$/, '$1'); }
  kind = ROUTE_KINDS.includes(kind) ? kind : 'web';
  const op = typeof openable === 'boolean' ? openable : (kind === 'web');
  const n = ++ROUTE_N;
  const row = document.createElement('div');
  row.className = 'route';
  if (typeof openable === 'boolean') row.dataset.roleManual = '1';
  row.innerHTML = '<input type="text" class="r-path ltr" dir="ltr"><span class="arr">→</span>'
                + '<input type="text" class="r-target ltr" dir="ltr">'
                + '<button type="button" class="link" aria-label="remove">✕</button>'
                + '<div class="r-opts"><div class="r-kind pills sm">'
                + ROUTE_KINDS.map(k => '<label><input type="radio" name="rk' + n + '" value="' + k + '"><span></span></label>').join('')
                + '</div><label class="rt-chk r-role"><input type="checkbox"><span></span></label>'
                + '<input type="text" class="r-lbl" maxlength="40">'
                + '<input type="text" class="r-rw ltr" dir="ltr" placeholder="Rewrite path (optional, e.g. /new/)" title="Internal path rewrite (uri replace) without exposing the new path via redirect">'
                + '</div><div class="hint r-help"></div><div class="r-warn" hidden></div>';
  row.querySelector('.r-path').value = path || '';
  row.querySelector('.r-target').value = target;
  row.querySelector('.r-kind input[value="' + kind + '"]').checked = true;
  row.querySelector('.r-role input').checked = op;
  const lblInp = row.querySelector('.r-lbl');
  lblInp.value = label || '';
  const rwInp = row.querySelector('.r-rw');
  rwInp.value = rewrite || '';
  row.querySelectorAll('.r-kind input').forEach(i => i.onchange = () => {
    if (!row.dataset.roleManual){
      row.querySelector('.r-role input').checked = (routeKind(row) === 'web');
    }
    routeTexts(row); routeCheck(row);
  });
  row.querySelector('.r-role input').onchange = () => {
    row.dataset.roleManual = '1';
  };
  row.querySelector('.r-path').onblur = e => { e.target.value = normPath(e.target.value); routeCheck(row); };
  row.querySelectorAll('.r-path, .r-target').forEach(i => i.oninput = () => routeCheck(row));
  routeTexts(row);
  row.querySelector('button').onclick = () => { row.remove(); syncRoutes(); rwSummary(); };
  $('#routes').appendChild(row);
  syncRoutes();
  routeCheck(row);
  return row;
}
$('#btn-route').onclick = () =>
  addRouteRow('', '', siteKind() === 'inbound' ? 'ws' : 'web').querySelector('.r-path').focus();

function rowRoute(r){
  const kind = routeKind(r);
  let target = r.querySelector('.r-target').value.trim();
  if (kind === 'h2c' && target){
    target = target.replace(/^[a-z0-9]+:\/\//i, '');
    if (/^\d+$/.test(target)) target = '127.0.0.1:' + target;
    target = 'h2c://' + target;
  }
  const lblEl = r.querySelector('.r-lbl');
  const rwEl = r.querySelector('.r-rw');
  return {path: normPath(r.querySelector('.r-path').value), target, kind, openable: routeRole(r), label: lblEl ? lblEl.value.trim() : '', rewrite: rwEl ? rwEl.value.trim() : ''};
}
function readRoutes(){
  return [...document.querySelectorAll('#routes .route')].map(rowRoute).filter(r => r.path || r.target);
}

// ---------------------------------------------------------------- route <-> x-ui inbound
// Same rules as route_problems() on the server: a route whose backend is the
// local port of an x-ui inbound must speak what that inbound speaks.
function routeInbound(target){
  const m = /^(?:(?:https?|h2c):\/\/)?(?:127\.0\.0\.1|localhost|\[::1\])?:?(\d{1,5})\/?$/.exec(target || '');
  return (m && STATE && STATE.xui_ports && STATE.xui_ports[m[1]]) || null;
}
function routeProblems(target, path, insecure, ib){
  const https = target.startsWith('https://'), h2c = target.startsWith('h2c://'), w = [];
  if (ib.sec === 'reality') return ['rw_reality'];
  if (ib.sec === 'tls' && !https) w.push('rw_tls_plain');
  else if (https && ib.sec !== 'tls') w.push('rw_plain_https');
  else if (https && !insecure) w.push('rw_verify');
  const grpcLike = ['xhttp', 'splithttp', 'grpc'].includes(ib.net);
  if (grpcLike && !h2c && ib.sec !== 'tls') w.push('rw_need_h2c');
  else if (h2c && ['ws', 'httpupgrade'].includes(ib.net)) w.push('rw_no_h2c');
  const ip = (ib.path || '').split('?')[0], rp = (path || '').replace(/\*+$/, '').replace(/\/+$/, '');
  if (ip && rp && ib.net !== 'grpc' && !ip.startsWith(rp)) w.push('rw_path');
  return w;
}
function routeCheck(row){
  const box = row.querySelector('.r-warn');
  const r = rowRoute(row);
  const ib = routeInbound(r.target);
  if (ib && !row.dataset.roleManual){
    row.querySelector('.r-role input').checked = false;
  }
  const warn = ib ? routeProblems(r.target, r.path, $('#f-panel').checked, ib) : [];
  row.classList.toggle('bad', warn.length > 0);
  const isRedir = /^redirect:/i.test(r.target || '');
  box.hidden = !ib && !isRedir;
  if (!ib){
    box.innerHTML = isRedir
      ? '<div class="rw-item"><span class="tag warn">Warning</span><span class="msg">'
        + (LANG === 'fa'
          ? 'استفاده از Redirect آدرس مقصد را در هدر Location لو می‌دهد. برای تغییر مسیر مخفی بدون لو رفتن دامنه/مسیر جدید، از فیلد Rewrite استفاده کنید.'
          : 'Redirect exposes the destination URL in the HTTP Location header. To migrate paths silently without leaking the new path/domain, use the Rewrite field instead.')
        + '</span></div>'
      : '';
    rwSummary();
    return;
  }
  const what = '#' + ib.id + (ib.remark ? ' ' + ib.remark : '') + ' · ' + ib.net + ' · ' + ib.sec
             + (ib.path ? ' · ' + ib.path : '');
  let h = '<div class="sline">' + t('sni_ib', '<bdi dir="ltr">' + esc(what) + '</bdi>') + '</div>';
  if (warn.length) h += '<div class="rw-head">' + esc(t('rw_this')) + '</div>';
  const ipath = normPath((ib.path || '').split('?')[0]);
  // a Reality inbound already routed straight to Xray on 443: this route is just unused
  const on443 = ((STATE && STATE.direct) || []).filter(x => String(x.id) === String(ib.id)).map(x => x.name);
  for (let w of warn){
    if (w === 'rw_reality' && on443.length) w = 'rw_reality_on443';
    h += '<div class="rw-item"><span class="tag warn">' + esc(t('rw_tag')) + '</span><span class="msg">'
       + esc(t(w, r.target.replace(/^\w+:\/\//, ''), ib.path || '-', r.path, on443.join(', '))) + '</span>'
       + (w === 'rw_reality' && $('#tab-btn-reality').hidden ? '' : '<button type="button" class="rw-fix" data-w="' + w + '">'
       + t('rw_fix_' + w.slice(3), '<bdi dir="ltr">' + esc(ipath) + '</bdi>') + '</button>') + '</div>';
  }
  box.innerHTML = h;
  box.querySelectorAll('.rw-fix').forEach(b => b.onclick = () => routeFix(row, b.dataset.w, ib));
  rwSummary();
}
function routeCheckAll(){ document.querySelectorAll('#routes .route').forEach(routeCheck); rwSummary(); }
function routeFix(row, w, ib){
  if (w === 'rw_reality'){ stopEdit(); setTab('reality'); return; }   // nothing in the route can fix it
  if (w === 'rw_reality_on443'){ row.remove(); syncRoutes(); rwSummary(); toast(t('rw_deleted')); return; }
  const tg = row.querySelector('.r-target');
  const port =(/(\d{1,5})\/?$/.exec(rowRoute(row).target) || [])[1] || '';
  const kind = k => { row.querySelector('.r-kind input[value="' + k + '"]').checked = true; routeTexts(row); };
  if (w === 'rw_tls_plain'){ if (routeKind(row) === 'h2c') kind('web'); tg.value = 'https://127.0.0.1:' + port; $('#f-panel').checked = true; }
  else if (w === 'rw_plain_https') tg.value = tg.value.trim().replace(/^https:\/\//i, '');
  else if (w === 'rw_verify') $('#f-panel').checked = true;
  else if (w === 'rw_need_h2c'){ kind('h2c'); tg.value = port; }
  else if (w === 'rw_no_h2c'){ kind('ws'); tg.value = port; }
  else if (w === 'rw_path') row.querySelector('.r-path').value = normPath((ib.path || '').split('?')[0]);
  routeCheckAll();
  toast(t('rw_fixed'));
}
// the note at the top of the form names the routes that will not connect
function rwSummary(){
  const bad = [...document.querySelectorAll('#routes .route.bad')];
  const box = $('#rw-sum');
  if (!box) return;
  box.hidden = !bad.length;
  if (!bad.length){ box.innerHTML = ''; return; }
  box.innerHTML = t('rw_sum', bad.map((r, i) => '<button type="button" class="link" dir="ltr" data-i="' + i + '">'
    + esc(rowRoute(r).path || '/') + '</button>').join(' '));
  box.querySelectorAll('button').forEach(b => b.onclick = () =>
    bad[+b.dataset.i].scrollIntoView({block: 'center', behavior: 'smooth'}));
}
$('#f-panel').addEventListener('change', routeCheckAll);

// ---------------------------------------------------------------- what is it
// Only shapes the form (guide, ticks, examples); nothing of it is saved.
function siteKind(){ return ($('#f-kind input:checked') || {}).value || 'web'; }
function kindTexts(){
  const k = siteKind();
  $('#howto-body').innerHTML = t('howto_' + k);
  // the field names say what goes in them for this kind of site
  $('label[for="f-target"]').textContent = t({panel: 't_panel', inbound: 't_inbound'}[k] || 'f_target');
  $('label[for="f-path"] span[data-t]').textContent = t(k === 'panel' ? 'p_panel' : 'f_path');
  $('#xui-row').hidden = !(k === 'panel' && STATE && STATE.xui);
  if (k !== 'panel') $('#xui-note').hidden = true;
  $('#f-target').placeholder = {web: '8088', panel: '2053', inbound: 'redirect:https://github.com'}[k] || '';
}
function setKind(k, apply){
  $('#f-kind input[value="' + k + '"]').checked = true;
  if (apply){
    $('#f-panel').checked = k === 'panel';
    if (k === 'inbound' && !document.querySelector('#routes .route')) addRouteRow('', '', 'ws');
  }
  kindTexts();
  if ((k === 'direct') !== $('#add').classList.contains('direct-mode')) directMode(k === 'direct');
}
document.querySelectorAll('#f-kind input').forEach(i => i.onchange = () => setKind(i.value, true));

// x-ui's own settings -> panel port, base path and subscription route(s)
$('#btn-xui').onclick = async () => {
  const r = await api('api/xui');
  if (!r.ok){ toast(t('xui_none'), true); return; }
  const x = r.xui;
  $('#f-target').value = x.target;
  $('#f-path').value = x.path;
  $('#f-panel').checked = true;
  const want = new Set(x.routes.map(r => r.path));
  document.querySelectorAll('#routes .route').forEach(row => {
    if (want.has(normPath(row.querySelector('.r-path').value))) row.remove();
  });
  for (const rt of x.routes) addRouteRow(rt.path, rt.target, 'web');
  syncRoutes();
  const dom = $('#f-domain').value.trim() || 'your-domain';
  let h = t('xui_done', esc(x.web_port), esc(x.path || '/'),
            x.sub && x.routes.length ? t('xui_done_sub', esc(x.sub.path), esc(x.sub.port)) : '');
  if (x.sub){
    const uri = 'https://' + dom + x.sub.path;
    if (x.sub.uri.replace(/\/?$/, '/') !== uri) h += '<br>' + t('xui_uri', esc(uri), esc(x.sub.uri || '-'));
  }
  if ((x.web_listen || '') !== '127.0.0.1' || (x.sub && (x.sub.listen || '') !== '127.0.0.1')) h += '<br>' + t('xui_listen');
  $('#xui-note').innerHTML = h;
  $('#xui-note').hidden = false;
  if (+$('#add').dataset.step === 1) stepSet(2);
  $('#f-domain').readOnly ? $('#f-target').focus() : $('#f-domain').focus();
};

// with extra lines the site may do without a main backend
function syncExtra(){ $('#f-target').required = !$('#f-extra').value.trim(); }
$('#f-extra').oninput = syncExtra;
$('#drop-raw').onclick = () => { const d = EDITING && EDITING.domain; stopEdit(); if (d) openRaw(d); };

// ---------------------------------------------------------------- form
function formTexts(){
  $('#form-title').textContent = t('form_add');
  if (EDITING) $('#edit-title').textContent = t('form_edit', EDITING.domain);
  $('#btn-add').textContent = t(EDITING ? 'btn_save' : siteKind() === 'direct' ? 'd_save' : 'btn_add');
  document.querySelectorAll('#routes .route').forEach(routeTexts);
  if (EDITING && EDITING.imported) $('#edit-note').innerHTML = t('note_imported');
  $('#name-list').innerHTML = t('name_ideas').split('|').map(n => '<option value="' + esc(n) + '">').join('');
  if (EDITING && EDITING.unknown && EDITING.unknown.length)
    $('#drop-text').innerHTML = t('note_drop', EDITING.unknown.map(u => '<code>' + esc(u) + '</code>').join(', '));
  kindTexts();  asum();
}

// names :443 hands straight to an x-ui inbound that have no site here (Reality, mostly)
function directHtml(d){
  const list = (d.direct || []).filter(x => !(d.sites || []).some(s => s.domain === x.name));
  if (!list.length) return '';
  let h = '<h3 class="dhead">' + esc(t('d_list_t')) + '</h3><p class="sec-d">' + esc(t('d_list_d')) + '</p><div class="slist">';
  for (const x of list){
    const kind = x.kind === 'reality' ? 'Reality' : x.kind === 'tls' ? 'TLS' : (x.kind || '?');
    const brw = x.kind === 'reality' ? t('d_brw_real', '<code>' + esc((x.real || x.name).replace(/:443$/, '')) + '</code>')
              : x.kind === 'tls' ? esc(t('d_brw_nosite')) : esc(t('d_brw_other'));
    h += '<div class="site glass">'
      +  '<div><span class="lbl">' + esc(t('th_domain')) + '</span>'
      +  (x.remark ? '<div class="sname">' + esc(x.remark) + '</div>' : '')
      +  '<div class="dom ltr">' + esc(x.name) + '</div></div>'
      +  '<div><span class="lbl">' + esc(t('th_backend')) + '</span><div>' + esc(t('sni_cli')) + '</div><div class="sline">' + brw + '</div></div>'
      +  '<div><span class="lbl">' + esc(t('th_notes')) + '</span><span class="tag cdn">' + esc(kind) + '</span>'
      +  '<span class="tag"><span class="ltr">' + esc(x.target) + '</span></span></div>'
      +  '<div class="acts">' + (x.id ? '<button class="link" data-off="' + x.id + '" data-port="' + esc(x.target.split(':').pop()) + '">' + esc(t('rl_take')) + '</button>' : '') + '</div></div>';
  }
  return h + '</div>';
}

// ---- "Xray config directly on 443": pick an x-ui inbound, Save does the rest
let DIRECT = null;
function directIbs(){
  if (!DIRECT) return [];
  return (DIRECT.tls_inbounds || []).map(x => Object.assign({t: 'tls'}, x))
    .concat((DIRECT.inbounds || []).map(x => Object.assign({t: 'reality'}, x)));
}
function directNote(html){ $('#d-note').innerHTML = html || ''; $('#d-note').hidden = !html; }
async function directLoad(){
  $('#d-ib').innerHTML = '<option value="">' + esc(t('loading')) + '</option>';
  directNote('');
  try { DIRECT = await api('api/reality'); } catch (_) { DIRECT = null; }
  if (siteKind() !== 'direct') return;
  const ibs = directIbs();
  if (!DIRECT || !DIRECT.xui) directNote(esc(t('xui_none')));
  else if (!DIRECT.front) directNote(esc(t('d_nofront')));
  else if (!ibs.length) directNote(esc(t('d_none')));
  $('#d-ib').innerHTML = '<option value="">' + esc(t('d_choose')) + '</option>' + ibs.map((x, i) => {
    const what = x.t === 'reality' ? 'Reality · ' + (x.names.join(', ') || '?')
               : (x.proto || '').toUpperCase() + ' + TLS · ' + ((x.via && x.via[0]) || x.tls_name || '?');
    return '<option value="' + i + '">' + esc((x.remark || '#' + x.id) + ' — ' + what + (x.on443 ? '  ✓ 443' : '')) + '</option>';
  }).join('');
  directPick();
}
function directPick(){
  const ib = directIbs()[parseInt($('#d-ib').value, 10)];
  $('#sni-box').hidden = true;
  $('#f-domain').readOnly = false;
  if (!ib){ $('#d-hint').innerHTML = ''; return; }
  if (DIRECT && DIRECT.front) directNote(ib.on443 ? esc(t('d_already')) : '');
  if (ib.t === 'reality'){
    $('#f-domain').value = ib.names.join(', ');
    $('#f-domain').readOnly = true;
    $('#d-hint').innerHTML = t('d_reality_h', '<code>' + esc((ib.target || ib.names[0] || '').replace(/:443$/, '')) + '</code>');
    return;
  }
  const dom = (ib.via && ib.via[0]) || ib.tls_name || '';
  $('#f-domain').value = dom;
  $('#d-hint').innerHTML = t('d_tls_h');
  const site = (SITES || []).find(x => x.domain === dom);
  if (site && !plainSite(site)){
    directNote(t('d_site_kept', '<b>' + esc(site.name || site.domain) + '</b>') + (ib.on443 ? '<br>' + esc(t('d_already')) : ''));
    return;
  }
  sbSet(site || {domain: dom || '…', target: 'respond:404', sni_fallback: '1'});
  $('#sni-box').hidden = false;
}
$('#d-ib').onchange = directPick;
$('#f-domain').addEventListener('input', () => {
  if (siteKind() === 'direct' && !$('#sni-box').hidden)
    $('#sb-d').innerHTML = t('sb_d', esc($('#f-domain').value.trim() || '…'));
});
function directMode(on){
  $('#add').classList.toggle('direct-mode', on);
  $('#direct-box').hidden = !on;
  $('#btn-add').textContent = t(EDITING ? 'btn_save' : on ? 'd_save' : 'btn_add');
  if (on){ $('#f-target').required = false; directLoad(); return; }
  $('#sni-box').hidden = !$('#add').classList.contains('sni-simple');
  $('#f-domain').readOnly = !!EDITING;
  if (!$('#add').classList.contains('sni-simple')) syncExtra();
}
// a site this form may rewrite with just "what does a browser see"
function plainSite(s){ return !!(s && s.form_ok && !s.routes.length && !s.paths.length && !s.extra && !s.blocks && !(s.aliases || []).length && !s.host_header && !s.behind_xray); }
async function directSave(){
  const ib = directIbs()[parseInt($('#d-ib').value, 10)];
  if (!ib){ toast(t('d_choose'), true); $('#d-ib').focus(); return; }
  const dom = $('#f-domain').value.trim().toLowerCase();
  let target = '';
  const keep = (SITES || []).find(x => x.domain === dom);
  if (ib.t === 'tls'){
    if (!dom){ toast(t('d_need_dom'), true); $('#f-domain').focus(); return; }
  }
  if (ib.t === 'tls' && (!keep || plainSite(keep))){
    const [v, miss] = sbTarget();
    if (miss){ toast(t(miss), true); $(sbKind() === 'redirect' ? '#sb-url' : '#sb-app').focus(); return; }
    target = v;
  }
  busy = true;
  $('#btn-add').disabled = true;
  $('#btn-add').textContent = t('working');
  const outs = [];
  let ok = true;
  try {
    if (ib.t === 'tls'){
      // the site keeps the certificate and is what a browser sees (through Xray's fallback)
      const site = (SITES || []).find(x => x.domain === dom);
      const body = {domain: dom, name: $('#f-name').value.trim() || (site && site.name) || '', target: target,
                    routes: [], paths: [], host_header: '', panel: false, no_tls: false, behind_xray: false,
                    cert: site && site.cert_via === 'cloudflare' ? 'cloudflare' : 'caddy', extra: ''};
      if (!site || plainSite(site)){
        let r;
        try {
          r = await api(site ? 'api/edit' : 'api/add', body);
        } catch (err) {
          await new Promise(res => setTimeout(res, 2500));
          try { await load(); } catch (_) {}
          r = {ok: SITES.some(x => x.domain === dom), out: 'Saved (proxy reloaded)'};
        }
        outs.push(r.out || ''); ok = r.ok;
      }
    }
    if (ok){
      let r;
      try {
        r = await api('api/reality', {action: 'on443', id: ib.id, name: ib.t === 'tls' ? dom : ''});
      } catch (err) {
        await new Promise(res => setTimeout(res, 2500));
        try { await load(); } catch (_) {}
        r = {ok: true, out: 'Applied on :443 (proxy reloaded)'};
      }
      outs.push(r.out || ''); ok = r.ok;
    }
  } finally {
    busy = false;
    $('#btn-add').disabled = false;
  }
  const title = t('k_direct') + ' ' + (dom || ib.remark);
  toast(ok ? t('toast_live', dom || ib.remark) : t('toast_failed'), !ok);
  show(title, outs.join('\n'));
  $('#form-out-title').textContent = title;
  $('#form-out').innerHTML = paint(outs.join('\n')) || esc(t('no_output'));
  $('#form-out-card').hidden = false;
  if (ok) stopEdit(); else formTexts();
  $('#form-out-card').scrollIntoView({behavior:'smooth', block:'nearest'});
  refresh();
}

// what a browser gets on a name the SNI router hands to Xray, in words
function sniSees(s){
  if (!s.sni_fallback) return esc(t('sni_none'));
  const v = s.target || '';
  if (v.startsWith('redirect:')) return t('sni_redir', '<code>' + esc(v.slice(9)) + '</code>');
  if (/^respond:/.test(v)) return esc(t('sni_404'));
  return t('sni_app', '<code>' + esc(v) + '</code>');
}
// such a name only needs one answer - "what does a browser see?" - unless the
// site has more than the simple box can show
function sniSimple(s){
  return !!(s && s.sni && s.form_ok && !s.routes.length && !s.paths.length && !s.extra && !s.blocks && !(s.aliases || []).length && !s.host_header);
}
function sbSet(s){
  const v = s.target || '';
  let k = 'app';
  $('#sb-url').value = ''; $('#sb-app').value = '';
  if (v.startsWith('redirect:')){ k = 'redirect'; $('#sb-url').value = v.slice(9); }
  else if (/^respond:/.test(v)) k = 'none';
  else $('#sb-app').value = v;
  document.querySelector('#sni-box input[name=sbk][value="' + k + '"]').checked = true;
  $('#sb-d').innerHTML = t('sb_d', esc(s.domain));
  $('#sb-nofb').hidden = !!s.sni_fallback;
  sbSync();
}
function sbKind(){ return (document.querySelector('#sni-box input[name=sbk]:checked') || {}).value || 'app'; }
function sbSync(){
  const k = sbKind();
  $('#sb-url').hidden = k !== 'redirect';
  $('#sb-app').hidden = k !== 'app';
}
// the simple box -> the form's main backend; [value, missing-message key]
function sbTarget(){
  const k = sbKind();
  if (k === 'none') return ['respond:404', ''];
  if (k === 'redirect'){
    let u = $('#sb-url').value.trim();
    if (!u) return ['', 'sb_need_url'];
    if (!/^https?:\/\//.test(u)) u = 'https://' + u;
    return ['redirect:' + u.replace(/\/+$/, ''), ''];
  }
  const a = $('#sb-app').value.trim();
  return a ? [a, ''] : ['', 'sb_need_app'];
}
function sbOn(on){
  $('#add').classList.toggle('sni-simple', on);
  $('#sni-box').hidden = !on;
  $('#f-target').required = !on && !$('#f-extra').value.trim();
}
document.querySelectorAll('#sni-box input[name=sbk]').forEach(i => i.onchange = sbSync);
$('#sb-full').onclick = () => {
  const [v] = sbTarget();
  if (v) $('#f-target').value = v;
  sbOn(false);
};

function startEdit(s){
  EDITING = s;
  $('#k-direct').hidden = true;      // an existing site is edited as a site
  $('#howto').open = false;          // the step-by-step guide is for adding
  $('#f-domain').value  = s.domain;
  $('#f-name').value    = s.name || '';
  $('#f-target').value  = s.target;
  $('#f-path').value    = s.paths.length ? s.paths[0] : '';
  $('#f-path-open').checked = s.path_open !== false;
  $('#f-path-lbl').value = s.path_label || '';
  $('#f-host').value    = s.host_header || '';
  $('#f-panel').checked = !!(s.insecure || s.nobuffer);
  $('#f-notls').checked = !!s.no_tls;
  $('#f-xray').checked  = !!s.behind_xray;
  $('#f-cert').value    = s.cert_via === 'cloudflare' ? 'cloudflare'
                        : (s.cert === 'certbot' || s.cert === 'internal') ? s.cert : 'caddy';
  syncCert();
  XRAY_TOUCHED = true;
  $('#routes').innerHTML = '';
  for (const r of s.routes){
    const op = typeof r.openable === 'boolean' ? r.openable
      : !(r.kind === 'ws' || r.kind === 'h2c' || /^h2c:\/\//.test(r.target || '') || r.inbound);
    addRouteRow(r.path, r.target, r.kind, op, r.label || '', r.rewrite || '');
  }
  syncRoutes();
  routeCheckAll();
  $('#f-extra').value = s.extra || '';
  $('#f-aliases').value = (s.aliases || []).join(', ');
  $('#f-noenc').checked = !!s.no_encode;
  $('#f-blocks').value = s.blocks || '';
  $('#sec-extra').open = !!(s.extra || s.blocks || (s.aliases || []).length || s.no_encode);
  syncExtra();
  setKind(s.routes.some(r => r.kind === 'ws' || r.kind === 'h2c') ? 'inbound'
        : ((s.insecure || s.nobuffer) && !(s.target || '').startsWith('/')) ? 'panel' : 'web', false);
  $('#f-domain').readOnly = true;
  $('#edit-note').hidden = !s.imported;
  $('#drop-note').hidden = !(s.unknown && s.unknown.length);
  $('#form-card').classList.add('editing');
  $('#btn-cancel').hidden = false;
  $('#form-out-card').hidden = true;
  formTexts();
  if (sniSimple(s)){ sbSet(s); sbOn(true); } else sbOn(false);
  $('#sni-note').innerHTML = s.sni && !sniSimple(s) ? t('sni_edit_note', '<code>' + esc(s.sni) + '</code>') : '';
  $('#sni-note').hidden = !(s.sni && !sniSimple(s));
  // edit beside the list, in the Sites tab
  SEL = s.domain;
  $('#sd-form').appendChild($('#form-card'));
  stepSet(0);
  sdPaint();
  $('#sd-drawer').scrollTop = 0;
  document.documentElement.classList.add('sdopen');
  setTimeout(() => { if (EDITING) $('#f-target').focus({preventScroll:true}); }, 230);
}

function stopEdit(){
  EDITING = null;
  SEL = null;
  document.documentElement.classList.remove('sdopen');
  $('#form-slot').appendChild($('#form-card'));
  if ($('#edit-dlg').open) $('#edit-dlg').close();
  $('#add').reset();
  $('#routes').innerHTML = '';
  syncRoutes();
  rwSummary();
  $('#f-xray').checked = false;
  $('#f-cert').value = 'caddy';
  syncCert();
  XRAY_TOUCHED = false;
  $('#f-domain').readOnly = false;
  $('#edit-note').hidden = true;
  $('#drop-note').hidden = true;
  $('#f-extra').value = '';
  $('#f-aliases').value = '';
  $('#f-noenc').checked = false;
  $('#f-path-open').checked = true;
  $('#f-path-lbl').value = '';
  $('#f-blocks').value = '';
  $('#sec-extra').open = false;
  syncExtra();
  setKind('web', false);
  $('#form-card').classList.remove('editing');
  $('#btn-cancel').hidden = true;
  $('#k-direct').hidden = false;
  $('#howto').open = true;
  $('#sni-note').hidden = true;
  sbOn(false);
  formTexts();
  stepSet(1);
  sdPaint();
}

// Adding goes in three steps: what, address and routes, certificate and options.
function stepSet(n){
  const f = $('#add');
  if (!n){ delete f.dataset.step; return; }
  f.dataset.step = n;
  document.querySelectorAll('#stp [data-go]').forEach(b => {
    const g = +b.dataset.go;
    b.classList.toggle('on', g === n);
    b.classList.toggle('done', g < n);
    b.setAttribute('aria-current', g === n ? 'step' : 'false');
  });
  asum();
}
function stepNext(){
  const n = +$('#add').dataset.step || 1;
  if (n === 2){
    for (const el of document.querySelectorAll('#add [data-st="2"] input, #add [data-st="2"] select'))
      if (el.offsetParent && !el.checkValidity()){ el.reportValidity(); return false; }
  }
  if (n >= 3) return false;
  stepSet(n + 1);
  window.scrollTo({top: 0, behavior: 'smooth'});
  return true;
}
$('#stp-next').onclick = stepNext;
$('#stp-back').onclick = () => { stepSet(Math.max(1, (+$('#add').dataset.step || 1) - 1)); window.scrollTo({top: 0, behavior: 'smooth'}); };
document.querySelectorAll('#stp [data-go]').forEach(b => b.onclick = () => {
  const g = +b.dataset.go;
  if (g <= (+$('#add').dataset.step || 1)) return stepSet(g);
  while ((+$('#add').dataset.step || 1) < g && stepNext());
});
// Enter in a field moves on a step instead of saving half a form
$('#add').addEventListener('submit', e => {
  const n = +$('#add').dataset.step;
  if (n && n < 3 && !($('#add').classList.contains('direct-mode') && n === 2)){
    e.preventDefault(); e.stopImmediatePropagation(); stepNext();
  }
}, true);

// what the site will be, kept up to date beside the form
function asum(){
  const box = $('#asum');
  if (!box) return;
  const k = siteKind();
  const dom = $('#f-domain').value.trim().toLowerCase();
  const tg = $('#f-target').value.trim();
  const pth = $('#f-path').value.trim();
  const rts = readRoutes().filter(r => r.path && r.target);
  const notls = $('#f-notls').checked, xray = $('#f-xray').checked;
  const dash = '<span class="dash">—</span>';
  const m = v => v ? '<span class="m">' + esc(v) + '</span>' : dash;
  const rows = [[t('as_kind'), esc(t('k_' + k))], [t('as_domain'), m(dom)]];
  if (k === 'direct'){
    const o = $('#d-ib').selectedOptions[0];
    rows.push([t('as_ib'), o && $('#d-ib').value !== '' ? bd(o.textContent) : dash]);
  } else {
    rows.push([t('as_target'), m(tg)]);
    if (pth) rows.push([t('as_path'), m(pth)]);
    rows.push([t('as_routes'), rts.length ? String(rts.length) : dash]);
    rows.push([t('as_cert'), bd(notls ? t('as_plain') : xray ? t('as_xray') : ($('#f-cert').selectedOptions[0] || {}).textContent || '')]);
    rows.push([t('as_type'), esc([$('#f-panel').checked && t('c_panel'), notls && t('c_notls'), xray && t('c_xray')].filter(Boolean).join(' · ') || t('as_web'))]);
  }
  const host = dom || 'example.com';
  let brw = '<div class="u">' + esc((notls ? 'http://' : 'https://') + host + (pth ? pth.replace(/\/?$/, '/') : '/')) + '</div>';
  if (k !== 'direct')
    brw += '<div class="p">' + (dom && tg ? t('as_brw', '<bdi dir="ltr" class="m">' + esc(tg) + '</bdi>') : esc(t('as_brw_none'))) + '</div>';
  for (const r of rts) brw += '<div class="r">' + esc(host + r.path) + ' → ' + esc(r.target) + '</div>';
  box.innerHTML = '<h3>' + esc(t('as_t')) + '</h3><div class="brw">' + brw + '</div><dl>'
    + rows.map(([a, b]) => '<div><dt>' + esc(a) + '</dt><dd>' + b + '</dd></div>').join('') + '</dl>';
}
$('#add').addEventListener('input', asum);
$('#add').addEventListener('change', asum);
$('#add').addEventListener('click', () => setTimeout(asum, 0));

// No certificate to choose when the site is plain HTTP or Xray holds it.
function syncCert(){ $('#f-cert').disabled = $('#f-notls').checked || $('#f-xray').checked; }
$('#f-xray').onchange = () => { XRAY_TOUCHED = true; syncCert(); };
$('#f-notls').onchange = syncCert;
$('#btn-cancel').onclick = () => { SEL = null; stopEdit(); };
$('#edit-close').onclick = () => { if (!busy) stopEdit(); };
// Esc closes the window too, but not while a save is running
$('#edit-dlg').addEventListener('cancel', e => { if (busy) e.preventDefault(); });
$('#edit-dlg').addEventListener('close', () => { if (EDITING) stopEdit(); });

$('#add').onsubmit = async e => {
  e.preventDefault();
  if (busy) return;
  if ($('#add').classList.contains('direct-mode')) return directSave();
  if ($('#add').classList.contains('sni-simple')){
    const [v, miss] = sbTarget();
    if (miss){ toast(t(miss), true); $(sbKind() === 'redirect' ? '#sb-url' : '#sb-app').focus(); return; }
    $('#f-target').value = v;
  }
  // the commonest slip: the panel's base path typed as its backend
  const tv = $('#f-target').value.trim();
  const isFsDir = /^\/(var|srv|opt|home|usr|root|www|data|mnt|tmp)\//i.test(tv);
  if ($('#f-panel').checked && tv.startsWith('/') && !isFsDir){
    if (!$('#f-path').value.trim()) $('#f-path').value = tv;
    $('#f-target').value = '';
    toast(t('err_panel_path', tv), true);
    $('#f-target').focus();
    return;
  }
  const body = {
    domain: $('#f-domain').value.trim(),
    name: $('#f-name').value.trim(),
    target: $('#f-target').value.trim(),
    routes: readRoutes(),
    paths: $('#f-path').value.trim() ? [$('#f-path').value.trim()] : [],
    path_open: $('#f-path-open').checked,
    path_label: $('#f-path-lbl').value.trim(),
    host_header: $('#f-host').value.trim(),
    panel: $('#f-panel').checked,
    no_tls: $('#f-notls').checked,
    behind_xray: $('#f-xray').checked,
    cert: $('#f-cert').value,
    extra: $('#f-extra').value,
    aliases: $('#f-aliases').value.trim(),
    no_encode: $('#f-noenc').checked,
    blocks: $('#f-blocks').value
  };
  const editing = !!EDITING;
  busy = true;
  $('#btn-add').disabled = true;
  $('#btn-add').textContent = t('working');
  let r = null;
  try {
    r = await api(editing ? 'api/edit' : 'api/add', body);
  } catch (err) {
    // Front proxy (e.g. DNSGuard) may have restarted mid-request; wait briefly and sync state
    await new Promise(res => setTimeout(res, 2500));
    try { await load(); } catch (_) {}
    const exists = SITES.some(x => x.domain === body.domain);
    r = {ok: exists, out: exists ? 'Saved (connection reset during proxy reload)' : String(err)};
  } finally {
    $('#btn-add').disabled = false;
    busy = false;
  }
  toast(r.ok ? t(editing ? 'toast_updated' : 'toast_live', body.domain) : t('toast_failed'), !r.ok);
  const title = (editing ? t('edit') : t('btn_add')) + ' ' + body.domain;
  show(title, r.out);
  // the output stays under the form too: behind Xray it holds the fallback row to add
  $('#form-out-title').textContent = title;
  $('#form-out').innerHTML = r.out ? paint(r.out) : esc(t('no_output'));
  $('#form-out-card').hidden = false;
  if (r.ok) stopEdit(); else formTexts();
  // a saved edit closes its window; the output is still under Diagnostics
  if (editing && r.ok) $('#form-out-card').hidden = true;
  else $('#form-out-card').scrollIntoView({behavior:'smooth', block:'nearest'});
  refresh();
};

$('#btn-out').onclick = async () => {
  await api('api/logout', {});
  location.reload();
};

$('#btn-doctor').onclick = async () => {
  if (busy) return;
  busy = true;
  $('#btn-doctor').disabled = true;
  setTab('diag');
  show(t('diag'), t('running'));
  const r = await api('api/doctor');
  busy = false;
  $('#btn-doctor').disabled = false;
  show(t('diag'), r.out);
};
$('#qa-doctor').onclick = () => $('#btn-doctor').click();

// ---------------------------------------------------------------- raw editor
let RAW = null;

async function openRaw(domain){
  const r = await api('api/config?domain=' + encodeURIComponent(domain));
  if (!r.ok){ toast(r.out || t('raw_read_fail'), true); return; }
  RAW = domain;
  $('#raw-title').textContent = domain;
  $('#raw-text').value = r.config;
  $('#raw-out').hidden = true;
  $('#raw').showModal();
  $('#raw-text').focus();
}
function closeRaw(){ RAW = null; $('#raw').close(); }
$('#raw-close').onclick = closeRaw;
$('#raw-cancel').onclick = closeRaw;

// Tab inserts a tab instead of leaving the editor; Caddyfiles are tab-indented.
$('#raw-text').addEventListener('keydown', e => {
  if (e.key !== 'Tab' || e.shiftKey) return;
  e.preventDefault();
  const el = e.target;
  el.setRangeText('\t', el.selectionStart, el.selectionEnd, 'end');
});

$('#raw-save').onclick = async () => {
  if (busy || !RAW) return;
  const domain = RAW;
  busy = true;
  $('#raw-save').disabled = true;
  const r = await api('api/put', {domain, config: $('#raw-text').value});
  $('#raw-save').disabled = false;
  busy = false;
  toast(r.ok ? t('raw_saved', domain) : t('raw_rejected'), !r.ok);
  show(t('config') + ' ' + domain, r.out);
  // a rejection keeps the editor open, so show why right inside it
  $('#raw-out').innerHTML = r.out ? paint(r.out) : esc(t('no_output'));
  $('#raw-out').hidden = !!r.ok;
  if (r.ok) closeRaw();
  refresh();
};


// ---------------------------------------------------------------- settings
const ICON_PICKS = ['🇮🇷','🇹🇷','🇩🇪','🇳🇱','🇫🇮','🇫🇷','🇬🇧','🇺🇸','🇦🇪','🇦🇲','⚡','🛡️','🚀','🌐','🏠','🎮'];
let DRAFT = null;            // unsaved identity while the settings tab is edited

function draftFromForm(){
  const on = document.querySelector('#b-colors .on');
  return {name: $('#b-name').value.trim(), icon: $('#b-icon').value.replace(/\s+/g, ''),
          color: on ? on.dataset.c : 'violet'};
}
function renderPreview(b){
  $('#b-prev-fav').src = favUrl(b);
  $('#b-prev-title').textContent = brandTitle(b);
  $('#b-prev-icon').textContent = b.icon || '';
  $('#b-prev-icon').hidden = !b.icon;
  $('#b-prev-name').textContent = b.name || t('b_noname');
}
function fillSettings(b){
  $('#b-name').value = b.name || '';
  $('#b-icon').value = b.icon || '';
  document.querySelectorAll('#b-colors button').forEach(x => x.classList.toggle('on', x.dataset.c === (b.color || 'violet')));
  renderPreview(b);
}
function onDraft(){ DRAFT = draftFromForm(); applyBrand(DRAFT); renderPreview(DRAFT); }

$('#b-colors').innerHTML = Object.entries(BRAND_COLORS).map(([k, c]) =>
  '<button type="button" data-c="' + k + '" aria-label="' + k + '" style="background:linear-gradient(135deg,' + c[0] + ',' + c[1] + ')"></button>').join('');
$('#b-emojis').innerHTML = ICON_PICKS.map(e => '<button type="button">' + e + '</button>').join('');
document.querySelectorAll('#b-colors button').forEach(x => x.onclick = () => {
  document.querySelectorAll('#b-colors button').forEach(y => y.classList.toggle('on', y === x));
  onDraft();
});
document.querySelectorAll('#b-emojis button').forEach(x => x.onclick = () => { $('#b-icon').value = x.textContent; onDraft(); });
$('#b-name').oninput = onDraft;
$('#b-icon').oninput = onDraft;
$('#b-revert').onclick = () => { DRAFT = null; fillSettings(BRAND); applyBrand(BRAND); };
$('#b-save').onclick = async () => {
  if (busy) return;
  busy = true;
  $('#b-save').disabled = true;
  const r = await api('api/brand', draftFromForm());
  $('#b-save').disabled = false;
  busy = false;
  if (r.ok){ BRAND = r.brand; DRAFT = null; fillSettings(BRAND); applyBrand(BRAND); toast(t('b_saved')); }
  else toast(r.out || t('toast_failed'), true);
};

// ---------------------------------------------------------------- activity log
function actLabel(cmd){
  const w = cmd.split(/\s+/), c = w[0];
  const key = {add:'act_add', del:'act_del', rm:'act_del', remove:'act_del', import:'act_import',
               adopt:'act_import', put:'act_put', fixbind:'act_fixbind', repair:'act_repair',
               uninstall:'act_uninstall', 'del-cert':'act_del_cert', renew:'act_renew', cert:'act_cert'}[c];
  if (!key) return c;
  if (c === 'add' && w.includes('--replace')) return t('act_add_r');
  return t(key);
}
function actTarget(cmd){
  const w = cmd.split(/\s+/).slice(1).filter(x => !x.startsWith('-') && /\./.test(x) && !x.startsWith('/'));
  return w.length ? w[0] : '';
}

async function loadLog(){
  const r = await api('api/log');
  if (!r || !r.log) return;
  LOG = r.log;
  renderLog(LOG);
  renderOvLog();
}

function renderLog(list){
  if (!list.length){ $('#log').innerHTML = '<div class="empty">' + esc(t('log_empty')) + '</div>'; return; }
  const open = new Set([...document.querySelectorAll('#log details[open]')].map(x => x.dataset.k));
  const fmt = new Intl.DateTimeFormat(LANG === 'fa' ? 'fa-IR' : 'en-GB',
                {year:'numeric', month:'short', day:'numeric', hour:'2-digit', minute:'2-digit'});
  let h = '';
  for (const e of list){
    const k = e.ts + e.cmd;
    const tgt = actTarget(e.cmd);
    h += '<details class="blk" data-k="' + esc(k) + '"' + (open.has(k) ? ' open' : '') + '>'
      +  '<summary><span class="dot ' + (e.ok ? 'up' : 'down') + '"></span>'
      +  '<span class="when">' + esc(fmt.format(new Date(e.ts * 1000))) + '</span>'
      +  '<span class="grow"><b>' + esc(actLabel(e.cmd)) + '</b>'
      +  (tgt ? ' <span class="ltr">' + esc(tgt) + '</span>' : '')
      +  (e.ok ? '' : ' <span class="tag bad">' + esc(t('failed')) + '</span>') + '</span>'
      +  '<span class="tag">' + esc(t(e.src === 'panel' ? 'src_panel' : 'src_cli')) + '</span>'
      +  '<span class="sub ltr">' + esc(e.who || '') + '</span></summary>'
      +  '<div class="cmd sub" style="margin-top:8px">$ smart-caddy ' + esc(e.cmd) + '</div>'
      +  '<h4>' + esc(t('log_changes')) + '</h4>'
      +  (e.diff ? '<pre>' + paintDiff(e.diff) + '</pre>' : '<div class="sub">' + esc(t('log_nodiff')) + '</div>')
      +  '<h4>' + esc(t('log_output')) + '</h4><pre>' + (e.out ? paint(e.out) : esc(t('no_output'))) + '</pre>'
      +  '</details>';
  }
  $('#log').innerHTML = h;
}
$('#btn-log').onclick = loadLog;

function refresh(){ load(); loadLog(); }

applyBrand(BRAND);
fillSettings(BRAND);
applyLang();
stopEdit();
{
  let first = location.hash.slice(1);
  if (!TABS.includes(first)) { try { first = localStorage.getItem('sc-tab') || ''; } catch(_) { first = ''; } }
  setTab(first || 'overview', !!first);
}
refresh();
setInterval(() => { if (!busy && !$('#raw').open && !$('#edit-dlg').open) refresh(); }, 20000);
</script>
</body>
</html>
"""


def main():
    if len(sys.argv) >= 4 and sys.argv[1] == "--init-auth":
        init_auth(sys.argv[2], sys.argv[3])
        print(AUTH_FILE)
        return

    if not load_auth():
        sys.stderr.write(
            f"no credentials at {AUTH_FILE}\n"
            f"create them with:  python3 {sys.argv[0]} --init-auth <user> <password>\n")
        sys.exit(1)

    if not os.path.exists(CLI):
        sys.stderr.write(f"smart-caddy CLI not found at {CLI}\n")
        sys.exit(1)
    if HOST not in ("127.0.0.1", "::1", "localhost"):
        sys.stderr.write(
            f"WARNING: binding to {HOST}. The panel authenticates, but it speaks\n"
            f"plain HTTP - put Caddy in front of it rather than exposing it.\n")
    threading.Thread(target=reality_watch, daemon=True).start()
    srv = ThreadingHTTPServer((HOST, PORT), Handler)
    sys.stderr.write(f"smart-caddy panel listening on http://{HOST}:{PORT}\n")
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
SMART_CADDY_UI_PY_PAYLOAD
}

# =============================================================================
#  panel - install the web UI behind Caddy basic auth
# =============================================================================
UI_PY="/usr/local/lib/smart-caddy/ui.py"
UI_UNIT="/etc/systemd/system/smart-caddy-ui.service"
UI_PORT_DEFAULT=9797
UI_SRC_OVERRIDE=""

# Where to look for a standalone smart_caddy_ui.py, in priority order.
# Deliberately does NOT list $UI_PY. That is where we *install* to, and an
# older copy sitting there used to win over the payload embedded in this
# script - so every upgrade silently kept running the previous panel.
ui_candidates() {
	printf '%s\n' \
		"$UI_SRC_OVERRIDE" \
		"$(dirname "$(readlink -f "$0")")/smart_caddy_ui.py" \
		"${SRC_DIR:+$SRC_DIR/smart_caddy_ui.py}" \
		"$PWD/smart_caddy_ui.py" \
		"${HOME:-/root}/smart_caddy_ui.py" \
		"/root/smart_caddy_ui.py" \
		"/opt/smart-caddy/smart_caddy_ui.py" \
		| awk 'NF && !seen[$0]++'
}

# A candidate counts only if it parses as Python and looks like our panel -
# a truncated download or a leftover placeholder must not be installed.
ui_is_valid() {
	python3 -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' "$1" 2>/dev/null \
		&& grep -q 'smart-caddy web panel' "$1" 2>/dev/null
}

# Print each candidate with whether it exists - shown when something is wrong.
ui_report() {
	local c
	while read -r c; do
		if   [[ ! -f "$c" ]];    then dim "missing $c"
		elif ! ui_is_valid "$c"; then dim "not the panel $c"
		else                          dim "found   $c"; fi
	done < <(ui_candidates)
}

# Resolve the panel source. Prefers a standalone file (so you can hack on it),
# otherwise writes out the copy embedded in this script - which is why the
# panel works from a single downloaded file with nothing else alongside it.
find_ui_source() {
	local c
	while read -r c; do
		[[ -f "$c" ]] || continue
		ui_is_valid "$c" || continue
		readlink -f "$c"; return 0
	done < <(ui_candidates)

	c=$(find /root /home /opt -maxdepth 4 -name 'smart_caddy_ui.py' \
	     -type f 2>/dev/null | head -1) || true
	[[ -n "$c" ]] && ui_is_valid "$c" && { echo "$c"; return 0; }

	if declare -F ui_payload >/dev/null 2>&1; then
		local tmp; tmp="$(mktemp /tmp/smart-caddy-ui.XXXXXX.py)"
		ui_payload > "$tmp"
		if python3 -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" "$tmp" 2>/dev/null; then
			echo "$tmp"; return 0
		fi
		rm -f "$tmp"
	fi

	# Nothing else worked: fall back to whatever is already installed.
	[[ -f "$UI_PY" ]] && ui_is_valid "$UI_PY" && { readlink -f "$UI_PY"; return 0; }
	return 1
}

# =============================================================================
#  Caddy's own SNI router (no DNSGuard needed)
#
#  The caddy-l4 module lets Caddy itself sit on :443/:80 as a name router,
#  the job DNSGuard does on servers that have it: a Reality SNI goes untouched
#  to its x-ui inbound on loopback, everything else to Caddy's sites on
#  127.0.0.1:8444 (:80 -> 127.0.0.1:8081) with a PROXY header, so the sites
#  still see the visitor's address. One process, nothing else to install.
# =============================================================================

SNI_PASS_FILE="/etc/smart-caddy-sni.conf"     # name=127.0.0.1:port, one per line
L4_PKG="github.com/mholt/caddy-l4"
SNI_HTTPS_PORT=8444
SNI_HTTP_PORT=8081

l4_module_ok() { caddy_has_module layer4; }
sni_mode_on()  { grep -q '# --- smart-caddy SNI router' "$CADDYFILE" 2>/dev/null; }

# Could this server switch the router on? Caddy holds :443 itself (or nothing
# does) and no other program fronts it.
sni_can_enable() {
	sni_mode_on && return 1
	[[ -n "$(caddy_front_port)" ]] && return 1
	local o; o="$(port_owner 443)"
	[[ -z "$o" || "$o" == caddy ]]
}

l4_install_module() {
	l4_module_ok && { ok "Caddy already has the layer4 module"; return 0; }
	have caddy || die "caddy is not installed"
	if ! caddy_add_module layer4 "$L4_PKG"; then
		dim "caddyserver.com or github.com must be reachable; behind a filter set https_proxy and run it again"
		die "could not add the module - Caddy is unchanged"
	fi
	if have apt-mark && apt-mark hold caddy >/dev/null 2>&1; then
		ok "caddy package held - apt upgrades will not replace this build"
	fi
	ok "Caddy now has the layer4 module"
}

# sni_conf <on|off|render> - rewrite the Caddyfile (and with on/off the site
# files) for the router. Prints the files it changed, one per line.
sni_conf() {
	python3 - "$1" "$CADDYFILE" "$SITES_DIR" "$SNI_PASS_FILE" "${FRONT_IP:-}" \
		"$SNI_HTTPS_PORT" "$SNI_HTTP_PORT" <<'PY'
import glob, os, re, sys
mode, cfile, sdir, passf, front, hport, pport = sys.argv[1:8]
BEGIN, END = "\t# --- smart-caddy SNI router (managed by 'smart-caddy sni') ---", "\t# --- end of SNI router ---"
RCOMMENT = "# http -> https (Caddy's automatic redirect is off on this server)"


def depth(s):
    s = re.sub(r'"[^"]*"', "", s.split("#", 1)[0])
    return s.count("{") - s.count("}")


def global_span(lines):
    """(start, end) line indexes of the global options block, or None."""
    for i, l in enumerate(lines):
        if not l.strip() or l.lstrip().startswith("#"):
            continue
        if l.strip() != "{":
            return None
        d = 1
        for j in range(i + 1, len(lines)):
            d += depth(lines[j])
            if d <= 0:
                return i, j
        return None
    return None


def sub_blocks(lines, a, b, pat):
    """Blocks directly inside lines[a+1:b] whose opening line matches pat."""
    out, d, i = [], 0, a + 1
    while i < b:
        if d == 0 and re.match(pat, lines[i]):
            bd, j = depth(lines[i]), i + 1
            while j < b and bd > 0:
                bd += depth(lines[j])
                j += 1
            out.append((i, j - 1))
            i = j
            continue
        d += depth(lines[i])
        i += 1
    return out


def routes():
    by_port = {}
    try:
        for l in open(passf):
            l = l.strip()
            n, _, t = l.partition("=")
            if n and re.fullmatch(r"[A-Za-z0-9.-]{1,253}", n) and re.fullmatch(r"127\.0\.0\.1:\d{1,5}", t):
                by_port.setdefault(t, []).append(n.lower())
    except OSError:
        pass
    return by_port


def l4_block():
    lis = (front or "") + ":"
    out = [BEGIN, "\tlayer4 {", f"\t\t{lis}443 {{"]
    for k, (t, names) in enumerate(sorted(routes().items()), 1):
        out += [f"\t\t\t@reality{k} tls sni {' '.join(sorted(names))}",
                f"\t\t\troute @reality{k} {{", f"\t\t\t\tproxy {t}", "\t\t\t}"]
    for port, up in (("443", hport), ("80", pport)):
        if port == "80":
            out += ["\t\t}", f"\t\t{lis}80 {{"]
        out += ["\t\t\troute {", "\t\t\t\tproxy {", "\t\t\t\t\tproxy_protocol v2",
                f"\t\t\t\t\tupstream 127.0.0.1:{up}", "\t\t\t\t}", "\t\t\t}"]
    out += ["\t\t}", "\t}", END]
    return out


def strip_l4(lines):
    if BEGIN in lines and END in lines:
        a, b = lines.index(BEGIN), lines.index(END)
        del lines[a:b + 1]
    return lines


changed = []
src = open(cfile).read()
lines = src.split("\n")
gs = global_span(lines)
if gs is None:
    lines = ["{", "}", ""] + lines
    gs = (0, 1)

if mode in ("on", "render"):
    lines = strip_l4(lines)
    gs = global_span(lines)
    if mode == "on":
        a, b = gs
        body = "\n".join(lines[a + 1:b])
        add = []
        for k, v in (("http_port", pport), ("https_port", hport), ("auto_https", "disable_redirects")):
            if not re.search(rf"^\s*{k}\s", body, re.M):
                add.append(f"\t{k} {v}")
        lines[a + 1:a + 1] = add
        gs = global_span(lines)
        # no HTTP server on :443 any more - "servers <ip>:443" blocks (HTTP/3 off) would point at nothing
        for x, y in reversed(sub_blocks(lines, *gs, r"\s*servers\s+\S*:443\s*\{")):
            del lines[x:y + 1]
            if x > 0 and "no HTTP/3" in lines[x - 1]:
                del lines[x - 1]
        gs = global_span(lines)
        cats = sub_blocks(lines, *gs, r"\s*servers\s*\{\s*$")
        wrap = ["\t\tlistener_wrappers {", "\t\t\tproxy_protocol {", "\t\t\t\tallow 127.0.0.1/32",
                "\t\t\t}", "\t\t\ttls", "\t\t}"]
        if cats:
            x, y = cats[0]
            block = "\n".join(lines[x:y])
            ins = ([] if "listener_wrappers" in block else wrap) + \
                  ([] if re.search(r"^\s*protocols\s", block, re.M) else ["\t\tprotocols h1 h2"])
            lines[x + 1:x + 1] = ins
        else:
            lines[gs[1]:gs[1]] = ["\tservers {"] + wrap + ["\t\tprotocols h1 h2", "\t}"]
        gs = global_span(lines)
    lines[gs[1]:gs[1]] = l4_block()
else:  # off
    lines = strip_l4(lines)
    gs = global_span(lines)
    a, b = gs
    keep = []
    for i, l in enumerate(lines):
        if a < i < b and re.match(rf"^\s*(http_port\s+{pport}|https_port\s+{hport}|auto_https\s+disable_redirects)\s*$", l):
            continue
        keep.append(l)
    lines = keep
    gs = global_span(lines)
    for x, y in reversed(sub_blocks(lines, *gs, r"\s*servers\s*\{\s*$")):
        for p, q in reversed(sub_blocks(lines, x, y, r"\s*listener_wrappers\s*\{")):
            if "allow 127.0.0.1/32" in "\n".join(lines[p:q + 1]):
                del lines[p:q + 1]

new = "\n".join(lines)
if new != src:
    open(cfile + ".sni-new", "w").write(new)
    changed.append(cfile)

if mode in ("on", "off"):
    for f in sorted(glob.glob(os.path.join(sdir, "*.caddy"))):
        t = open(f).read()
        if "behind an Xray fallback" in t:
            continue
        ls = t.split("\n")
        if mode == "on":
            # every block on loopback; the router is the only way in
            i, out, blocks = 0, [], []
            while i < len(ls):
                l = ls[i]
                if l.strip() and not l.startswith(("\t", " ", "#", "}")) and l.rstrip().endswith("{"):
                    head = l.rstrip()[:-1].strip()
                    out.append(l)
                    j, d, had = i + 1, 1, False
                    while j < len(ls) and d > 0:
                        x = ls[j]
                        if d == 1 and re.match(r"^\s*bind\s", x):
                            x = "\tbind 127.0.0.1"
                            had = True
                        d += depth(x)
                        out.append(x)
                        j += 1
                    if not had:
                        out.insert(len(out) - (j - i - 1), "\tbind 127.0.0.1")
                    blocks.append(head)
                    i = j
                    continue
                out.append(l)
                i += 1
            have_http = {re.sub(r"^http://", "", h).split(":")[0] for h in blocks if h.startswith("http://")}
            for h in blocks:
                if h.startswith("http://"):
                    continue
                for name in [x.strip(",") for x in h.split() if x.strip(",")]:
                    if name not in have_http and re.fullmatch(r"[A-Za-z0-9.*-]+", name):
                        while out and not out[-1].strip():
                            out.pop()
                        out += ["", RCOMMENT, f"http://{name} {{", "\tbind 127.0.0.1",
                                "\tredir https://{host}{uri} permanent", "}", ""]
            nt = "\n".join(out)
        else:
            # Xray fallback listeners belong to the router; without it the name reaches the site itself
            nt = re.sub(r"\n*# --- xray fallback listener \(smart-caddy\) ---\n.*?# --- end of xray fallback listener ---\n?",
                        "\n", t, flags=re.S)
            nt = re.sub(r"\n?" + re.escape(RCOMMENT) + r"\nhttp://\S+ \{\n\tbind 127\.0\.0\.1\n\tredir https://\{host\}\{uri\} permanent\n\}\n?", "\n", nt)
            nt = re.sub(r"^\tbind 127\.0\.0\.1$", f"\tbind {front}" if front else "\x00", nt, flags=re.M)
            nt = nt.replace("\x00\n", "")
            nt = nt.rstrip("\n") + "\n" if t.endswith("\n") else nt.rstrip("\n")
        if nt != t:
            open(f + ".sni-new", "w").write(nt)
            changed.append(f)
print("\n".join(changed))
PY
}

# =============================================================================
#  Xray fallback listeners for names the router hands to Xray
#
#  A name in the router's list (Caddy's SNI router or DNSGuard's SNI_PASS)
#  that points at a TLS inbound on loopback never reaches Caddy on :443 -
#  Xray gets the connection. Caddy still keeps that name's certificate (the
#  HTTP challenge comes in on :80), but whatever the site says - a redirect,
#  a cover site, a panel - would never be seen: a browser that is not an
#  Xray client got a reset. So each such site gets a second, plain HTTP
#  listener on loopback with the same content, and the Xray inbound a
#  fallback to it (PROXY v2, so the site still sees the visitor's address).
#  Both are kept in step on every change.
# =============================================================================

SNIFB_BEGIN="# --- xray fallback listener (smart-caddy) ---"
SNIFB_END="# --- end of xray fallback listener ---"
SNIFB_CHANGED=0
SNIFB_PAIRS=""

# name=127.0.0.1:port lines of the router that is in front of Caddy, if any
sni_routes_all() {
	if sni_mode_on; then
		[[ -r "$SNI_PASS_FILE" ]] && tr -d ' \r' < "$SNI_PASS_FILE"
	elif [[ -n "$(caddy_front_port)" && -r "$DNSGUARD_ENV" ]]; then
		grep -oP '^SNI_PASS=\K.*' "$DNSGUARD_ENV" | head -1 | tr -d ' \r' | tr ',' '\n'
	fi | grep -E '^[A-Za-z0-9.-]+=127\.0\.0\.1:[0-9]+$' || true
}

# Rewrite the fallback listener blocks in the site files (staged, so a
# rejected config rolls back). Sets SNIFB_CHANGED and SNIFB_PAIRS
# ("port domain target" lines for sni_fallback_xray).
sni_fallback_sync() {
	SNIFB_CHANGED=0; SNIFB_PAIRS=""
	[[ -d "$SITES_DIR" ]] && have python3 || return 0
	local out line f port
	out="$(SNIFB_ROUTES="$(sni_routes_all)" python3 - "$SITES_DIR" "$CADDYFILE" "$SNIFB_BEGIN" "$SNIFB_END" <<'PY'
import glob, os, re, subprocess, sys
sdir, cfile, BEGIN, END = sys.argv[1:5]
routes = {}
for l in os.environ.get("SNIFB_ROUTES", "").split():
    n, _, t = l.partition("=")
    routes.setdefault(n.lower(), t)


def depth(s):
    s = re.sub(r'"[^"]*"', "", s.split("#", 1)[0])
    return s.count("{") - s.count("}")


def drop_block(text):
    """text without our fallback block; and the port it had"""
    m = re.search(r"\n*" + re.escape(BEGIN) + r".*?" + re.escape(END) + r"\n?", text, re.S)
    if not m:
        return text, ""
    p = re.search(r"^http://\S+?:(\d+)\s*\{", m.group(0), re.M)
    return text[:m.start()] + "\n" + text[m.end():], p.group(1) if p else ""


def main_body(text, domain):
    """lines inside the site's own HTTPS block, minus bind and tls"""
    ls = text.split("\n")
    for i, l in enumerate(ls):
        if l.startswith(("\t", " ", "#")) or not l.rstrip().endswith("{"):
            continue
        if l.rstrip()[:-1].strip().lower() != domain:
            continue
        body, d, j, skip = [], 1, i + 1, 0
        while j < len(ls):
            x = ls[j]
            nd = d + depth(x)
            if nd <= 0:
                return body
            if skip:
                skip = skip + depth(x)
                if skip <= 0:
                    skip = 0
            elif d == 1 and re.match(r"^\s*(bind|tls)(\s|$)", x):
                if depth(x) > 0:
                    skip = depth(x)
            else:
                body.append(x)
            d = nd
            j += 1
        return None
    return None


used = set()
for f in glob.glob(os.path.join(sdir, "*.caddy")) + [cfile]:
    try:
        used |= {int(p) for p in re.findall(r":(\d{2,5})\b", open(f).read())}
    except OSError:
        pass
r = subprocess.run(["ss", "-Htln"], capture_output=True, text=True)
used |= {int(p) for p in re.findall(r":(\d+)\s", r.stdout)}

for f in sorted(glob.glob(os.path.join(sdir, "*.caddy"))):
    domain = os.path.basename(f)[:-6].lower()
    try:
        text = open(f).read()
    except OSError:
        continue
    if "behind an Xray fallback" in text:
        continue
    base, port = drop_block(text)
    target = routes.get(domain)
    body = main_body(base, domain) if target else None
    new = base
    if target and body is not None:
        if not port:
            port = next((str(p) for p in range(8200, 8300) if p not in used), "")
            if not port:
                continue
            used.add(int(port))
        while body and not body[0].strip():
            body.pop(0)
        blk = [BEGIN,
               f"# :443 for {domain} goes to Xray ({target}, SNI router); what Xray",
               "# does not take itself - a browser, a cover page - comes back here.",
               "# Rebuilt from the site above on every change: edit the site, not this.",
               f"http://{domain}:{port} {{", "\tbind 127.0.0.1"] + body + ["}", END]
        new = base.rstrip("\n") + "\n\n" + "\n".join(blk) + "\n"
        print(f"PAIR {port} {domain} {target}")
    if new != text:
        open(f + ".sfb-new", "w").write(new)
        print(f"FILE {f}")
PY
)" || return 0
	while IFS= read -r line; do
		case "$line" in
			"FILE "*)
				f="${line#FILE }"
				[[ -f "$f.sfb-new" ]] || continue
				[[ " ${_rb_old[*]:-} " == *" $f|"* ]] || stage_edit "$f"
				write_inplace "$f" "$f.sfb-new"
				SNIFB_CHANGED=1 ;;
			"PAIR "*)
				SNIFB_PAIRS+="${line#PAIR }"$'\n'
				port="${line#PAIR }"; port="${port%% *}"
				if ! grep -qF "servers 127.0.0.1:${port} {" "$CADDYFILE"; then
					ensure_global_server_block "127.0.0.1:${port}"
					SNIFB_CHANGED=1
				fi ;;
		esac
	done <<<"$out"
	return 0
}

# sync + validate + reload + x-ui, for callers outside apply (repair, reality on443)
sni_fallback_apply() {
	sni_fallback_sync
	if [[ $SNIFB_CHANGED -eq 1 ]]; then
		if caddy_validate >/dev/null 2>&1; then
			clear_stage
			systemctl reload caddy 2>/dev/null && ok "Caddy reloaded - names routed to Xray answer browsers again" \
				|| { warn "Caddy did not reload:"; last_caddy_error | sed 's/^/       /'; }
		else
			rollback; SNIFB_PAIRS=""; warn "Caddy rejected the Xray fallback listeners - files restored"
		fi
	fi
	sni_fallback_xray
}

# Give each Xray inbound behind a routed name its fallback to our listener
# (x-ui database; x-ui restarts only when something changed).
sni_fallback_xray() {
	[[ -n "$SNIFB_PAIRS" && -w "$XUI_DB" ]] && have python3 || return 0
	local out line restart=0
	out="$(SNIFB_PAIRS="$SNIFB_PAIRS" python3 - "$XUI_DB" "$REALITY_BACKUPS" <<'PY'
import json, os, shutil, sqlite3, sys, time
db, bdir = sys.argv[1:3]
LOOP = ("127.0.0.1", "localhost", "::1")
pairs = [l.split() for l in os.environ.get("SNIFB_PAIRS", "").splitlines() if len(l.split()) == 3]
try:
    c = sqlite3.connect(db, timeout=10)
    ibs = list(c.execute("select id, remark, port, listen, protocol, settings, stream_settings from inbounds"))
    table = bool(c.execute("select 1 from sqlite_master where type='table' and name='inbound_fallbacks'").fetchone())
except Exception as exc:
    print(f"WARN cannot read {db}: {exc}")
    sys.exit(0)
backed = False


def backup():
    global backed
    if not backed:
        os.makedirs(bdir, exist_ok=True)
        dst = os.path.join(bdir, "x-ui.db." + time.strftime("%Y%m%d-%H%M%S"))
        shutil.copy2(db, dst)
        print(f"BACKUP {dst}")
        backed = True


for port, domain, target in pairs:
    tport = int(target.rsplit(":", 1)[1])
    dest = f"127.0.0.1:{port}"
    ib = next((x for x in ibs if int(x[2] or 0) == tport and (x[3] or "") in LOOP), None)
    if not ib:
        continue
    iid, remark, _, _, proto, settings, stream = ib
    try:
        st, ss = json.loads(settings or "{}"), json.loads(stream or "{}")
    except ValueError:
        continue
    if proto not in ("vless", "trojan") or ss.get("security") != "tls" \
            or ss.get("network", "tcp") not in ("tcp", "raw") \
            or (proto == "vless" and st.get("decryption", "none") != "none"):
        print(f"SKIP inbound {iid} ({remark}) cannot fall back ({proto}/{ss.get('network')}/{ss.get('security')})"
              f" - {domain} only answers Xray clients on :443")
        continue
    if table:
        rows = list(c.execute("select name, alpn, path, dest from inbound_fallbacks where master_id=?", (iid,)))
    else:
        rows = [(f.get("name", ""), f.get("alpn", ""), f.get("path", ""), str(f.get("dest", "")))
                for f in (st.get("fallbacks") or [])]
    if any(str(d).strip() in (dest, port) for _, _, _, d in rows):
        continue
    has_default = any(not (n or a or p) for n, a, p, _ in rows)
    name = domain if has_default else ""
    backup()
    if table:
        order = (c.execute("select max(sort_order) from inbound_fallbacks where master_id=?", (iid,)).fetchone()[0] or 0) + 1
        c.execute("insert into inbound_fallbacks (master_id, child_id, name, alpn, path, dest, xver, sort_order)"
                  " values (?, 0, ?, '', '', ?, 2, ?)", (iid, name, dest, order if rows else 0))
    else:
        st.setdefault("fallbacks", []).append(dict({"dest": dest, "xver": 2}, **({"name": name} if name else {})))
        c.execute("update inbounds set settings=? where id=?", (json.dumps(st, indent=2), iid))
    c.commit()
    print(f"ADDED inbound {iid} ({remark}): fallback {('SNI ' + name + ' ') if name else ''}-> {dest} for {domain}")
PY
)" || return 0
	while IFS= read -r line; do
		case "$line" in
			"BACKUP "*) dim "x-ui database backup: ${line#BACKUP }" ;;
			"ADDED "*)  ok "Xray ${line#ADDED }"; restart=1 ;;
			"SKIP "*)   warn "${line#SKIP }" ;;
			"WARN "*)   warn "${line#WARN }" ;;
		esac
	done <<<"$out"
	if [[ $restart -eq 1 ]]; then
		if systemctl restart x-ui 2>/dev/null; then ok "x-ui restarted - Xray now hands browsers back to Caddy"
		else warn "could not restart x-ui - restart it by hand so the fallback takes effect"; fi
	fi
	return 0
}

# sni_write <on|off|render> - stage, write and validate; returns 1 (rolled back) on a bad config
sni_write() {
	local f list
	list="$(sni_conf "$1")" || { warn "could not rewrite the config"; return 1; }
	while IFS= read -r f; do
		[[ -n "$f" && -f "$f.sni-new" ]] || continue
		[[ " ${_rb_old[*]:-} " == *" $f|"* ]] || stage_edit "$f"
		write_inplace "$f" "$f.sni-new"
		rm -f "$f.sni-new"
	done <<<"$list"
	if ! caddy_validate >/dev/null 2>&1; then
		caddy_validate 2>&1 | grep -iE 'error|invalid' | head -5 | sed 's/^/       /' >&2
		rollback
		return 1
	fi
	return 0
}

cmd_sni() {
	local action="${1:-status}"
	[[ " $* " == *" --yes "* || " $* " == *" -y "* ]] && ASSUME_YES=1
	case "$action" in
		status)
			if sni_mode_on; then
				ok "Caddy's SNI router is on (:443 -> sites on 127.0.0.1:$SNI_HTTPS_PORT)"
				l4_module_ok || warn "but Caddy has lost its layer4 module - Caddy cannot start; fix: $SELF_NAME sni enable"
				if [[ -s "$SNI_PASS_FILE" ]]; then sed 's/^/       /' "$SNI_PASS_FILE"; else dim "no Reality routes yet"; fi
			elif sni_can_enable; then
				info "off - Caddy holds :443 itself; '$SELF_NAME sni enable' lets Reality share it"
			else
				info "off - another program fronts :443 here (DNSGuard?), so Caddy's router is not needed"
			fi ;;
		enable)
			need_root sni
			sni_mode_on && { ok "already on"; return 0; }
			sni_can_enable || die "Caddy does not hold :443 on this server (another program fronts it) - not needed here"
			hdr "Caddy's SNI router"
			info "Caddy moves its sites to 127.0.0.1:$SNI_HTTPS_PORT/$SNI_HTTP_PORT and routes :443/:80 by name"
			dim "sites stay at the same addresses; Caddy restarts once (a few seconds)"
			ask "Switch it on?" y || die "cancelled"
			l4_install_module
			has_stock_default_site && { remove_stock_default_site; ok "removed the caddy package's placeholder :80 site"; }
			touch "$SNI_PASS_FILE"
			sni_write on || die "Caddy rejected the new config - everything was rolled back, Caddy untouched"
			if systemctl restart caddy; then
				clear_stage
				ok "Caddy restarted - it now routes :443 and :80 by name"
			else
				warn "Caddy did not start:"; last_caddy_error | sed 's/^/       /'
				rollback; systemctl restart caddy || true
				die "rolled back - Caddy is as it was"
			fi
			if [[ -r "$XUI_DB" ]]; then
				dim "Reality inbounds on 127.0.0.1 are routed from now on; 'Put on :443' (or '$SELF_NAME reality on443 <id>') moves one there"
				cmd_reality sync || true
			fi ;;
		disable)
			need_root sni
			sni_mode_on || { ok "already off"; return 0; }
			ask "Switch Caddy's SNI router off? Reality configs on :443 stop working until they get their own port again." n || die "cancelled"
			sni_write off || die "Caddy rejected the config - nothing changed"
			if systemctl restart caddy; then
				clear_stage
				ok "off - Caddy serves :443/:80 itself again"
			else
				warn "Caddy did not start:"; last_caddy_error | sed 's/^/       /'
				rollback; systemctl restart caddy || true
				die "rolled back - the router is still on"
			fi ;;
		render)
			# new Reality routes: only the layer4 block changes, a reload is enough
			need_root sni
			sni_mode_on || die "Caddy's SNI router is off"
			sni_write render || die "Caddy rejected the new routes - rolled back"
			if systemctl reload caddy 2>/dev/null; then clear_stage; ok "routes applied (Caddy reloaded)"
			else rollback; systemctl reload caddy || true; die "reload failed - rolled back"; fi ;;
		*) die "usage: $SELF_NAME sni [status|enable|disable]" ;;
	esac
}

# =============================================================================
#  Reality on :443
#
#  A program on :443 that routes by name - DNSGuard (SNI_PASS) or Caddy's own
#  SNI router (SNI_PASS_FILE) - can hand an x-ui Reality inbound its own SNI
#  untouched, so Reality shares :443 with the sites. An inbound that listens on loopback is taken as meant for this:
#  'sync' gives each of its server names a line, drops lines whose inbound is
#  gone or changed its name, and points its share links at port 443.
# =============================================================================

XUI_DB="/etc/x-ui/x-ui.db"
REALITY_BACKUPS="/var/backups/smart-caddy"

# reality_py <status|check|sync|on443|off443> [inbound id]
# status prints JSON; check exits 3 when sync has work to do; sync/on443 print
# what they changed plus "RESTART <unit>" lines for the caller.
reality_py() {
	python3 - "$XUI_DB" "$DNSGUARD_ENV" "$REALITY_BACKUPS" "$@" <<'PY'
import json, os, random, re, shutil, sqlite3, string, subprocess, sys, time
db, envp, bdir, action = sys.argv[1:5]
arg = sys.argv[5] if len(sys.argv) > 5 else ""
arg2 = (sys.argv[6] if len(sys.argv) > 6 else "").lower()
LOOP = ("127.0.0.1", "localhost", "::1")


def inbounds(c):
    out = []
    for i, remark, port, listen, enable, ss, proto, st in c.execute(
            "select id, remark, port, listen, enable, stream_settings, protocol, settings from inbounds order by id"):
        try:
            s = json.loads(ss or "{}")
            se = json.loads(st or "{}")
        except ValueError:
            continue
        rs = s.get("realitySettings") or {}
        # TLS that Xray can take straight off :443 and hand browsers back from
        # (fallback): VLESS without encryption or Trojan, over plain TCP
        tls = (s.get("security") == "tls" and proto in ("vless", "trojan")
               and s.get("network", "tcp") in ("tcp", "raw")
               and (proto != "vless" or se.get("decryption", "none") == "none"))
        out.append({"id": i, "remark": remark or "", "port": int(port or 0), "listen": listen or "",
                    "enable": bool(enable), "reality": s.get("security") == "reality",
                    "names": [n.lower() for n in (rs.get("serverNames") or []) if n],
                    "target": str(rs.get("target") or rs.get("dest") or ""),
                    "proto": proto or "", "tls": tls,
                    "tls_name": str((s.get("tlsSettings") or {}).get("serverName") or "").lower()})
    return out


def managed(ibs):
    return {ib["port"]: ib for ib in ibs
            if ib["reality"] and ib["enable"] and ib["listen"] in LOOP and ib["names"]}


def has_hosts(c):
    return bool(c.execute("select 1 from sqlite_master where type='table' and name='hosts'").fetchone())


def rows(c, ib):
    if not has_hosts(c):
        return []
    return [{"id": r[0], "address": r[1], "port": int(r[2] or 0)}
            for r in c.execute("select id, address, port from hosts where inbound_id=? and is_disabled=0", (ib,))]


ROUTER = os.environ.get("REALITY_ROUTER", "dnsguard")


def read_pass():
    try:
        txt = open(envp).read()
    except OSError:
        return (None, []) if ROUTER != "caddy" else ("", [])
    if ROUTER == "caddy":
        raw = ",".join(l.strip() for l in txt.splitlines() if l.strip())
    else:
        m = re.search(r"^SNI_PASS=(.*)$", txt, re.M)
        raw = m.group(1) if m else ""
    pairs = []
    for part in raw.replace(" ", "").split(","):
        n, _, t = part.partition("=")
        if n and t:
            pairs.append((n.lower(), t))
    return txt, pairs


def listening(port):
    r = subprocess.run(["ss", "-Htln", f"sport = :{port}"], capture_output=True, text=True)
    return bool(r.stdout.strip())


def want_pass(ibs, pairs):
    """SNI_PASS as it should be, and why it differs."""
    man, ports = managed(ibs), {ib["port"] for ib in ibs}
    new, notes = [], []
    for n, t in pairs:
        h, _, p = t.rpartition(":")
        p = int(p) if p.isdigit() else -1
        if h in LOOP and p in man and n not in man[p]["names"]:
            notes.append(f"removed {n} -> {t} (inbound {man[p]['id']} now uses {', '.join(man[p]['names'])})")
            continue
        if h in LOOP and p > 0 and p not in ports and not listening(p):
            notes.append(f"removed {n} -> {t} (nothing listens there any more)")
            continue
        new.append((n, t))
    taken = dict(new)
    for p, ib in sorted(man.items()):
        for n in ib["names"]:
            t = f"127.0.0.1:{p}"
            if n in taken and taken[n] != t:
                notes.append(f"conflict: {n} already goes to {taken[n]} - inbound {ib['id']} left as it is")
            elif n not in taken:
                new.append((n, t))
                taken[n] = t
                notes.append(f"added {n} -> {t} (inbound {ib['id']} {ib['remark']})")
    return new, notes


def public_ip():
    r = subprocess.run(["ip", "-4", "route", "get", "1.1.1.1"], capture_output=True, text=True)
    m = re.search(r"\bsrc\s+(\S+)", r.stdout)
    return m.group(1) if m else ""


def want_rows(c, ibs):
    """Share links of loopback Reality inbounds must say port 443: their own
    port only exists on loopback. Returns [(sql, params, note)]."""
    if not has_hosts(c):
        return []
    todo = []
    tpl = c.execute("select * from hosts limit 1").fetchone()
    cols = [r[1] for r in c.execute("pragma table_info(hosts)")]
    for ib in managed(ibs).values():
        rs = rows(c, ib["id"])
        for r in rs:
            if r["port"] == ib["port"]:
                todo.append(("update hosts set port=443 where id=?", (r["id"],),
                             f"link {r['address']}:{r['port']} -> {r['address']}:443 (inbound {ib['id']})"))
        if not rs and tpl:
            ip = public_ip()
            if not ip:
                continue
            row = {}
            for k, v in zip(cols, tpl):
                if k == "id":
                    continue
                row[k] = ("[]" if str(v).startswith("[") else "") if isinstance(v, str) else (0 if isinstance(v, int) else v)
            now = int(time.time() * 1000)
            row.update(inbound_id=ib["id"], remark=ib["remark"], address=ip, port=443, security="same",
                       fingerprint="chrome", created_at=now, updated_at=now,
                       group_id="".join(random.choices(string.ascii_lowercase + string.digits, k=16)))
            row = {k: v for k, v in row.items() if k in cols}
            todo.append(("insert into hosts (%s) values (%s)" % (",".join(row), ",".join("?" * len(row))),
                         tuple(row.values()), f"link added: {ip}:443 (inbound {ib['id']} had none)"))
    return todo


def backup(path, tag):
    os.makedirs(bdir, exist_ok=True)
    dst = os.path.join(bdir, f"{tag}.{time.strftime('%Y%m%d-%H%M%S')}")
    shutil.copy2(path, dst)
    return dst


try:
    c = sqlite3.connect(db, timeout=10)
    ibs = inbounds(c)
except Exception as exc:
    print(f"cannot read {db}: {exc}")
    sys.exit(1)
txt, pairs = read_pass()

if action == "status":
    if os.environ.get("REALITY_FRONT") != "1":
        txt = None          # DNSGuard may exist here, but it is not in front of Caddy
    new, notes = want_pass(ibs, pairs) if txt is not None else (pairs, [])
    on = dict(pairs)
    out, tout = [], []
    for ib in ibs:
        if ib["tls"]:
            via = sorted(n for n, t in pairs if t == f"127.0.0.1:{ib['port']}")
            tout.append(dict(ib, local=ib["listen"] in LOOP, on443=bool(via), via=via))
        if not ib["reality"]:
            continue
        out.append(dict(ib, local=ib["listen"] in LOOP,
                        on443=bool(ib["names"]) and all(on.get(n) == f"127.0.0.1:{ib['port']}" for n in ib["names"]),
                        links=[f"{r['address']}:{r['port']}" for r in rows(c, ib["id"])]))
    print(json.dumps({"xui": True, "front": txt is not None, "router": ROUTER if txt is not None else "",
                      "can_enable": os.environ.get("REALITY_CAN_SNI") == "1",
                      "inbounds": out, "tls_inbounds": tout, "pass": pairs if txt is not None else [],
                      "in_sync": txt is None or (new == pairs and not want_rows(c, ibs)), "notes": notes}))
    sys.exit(0)

if txt is None:
    print("no router here - Reality on :443 needs DNSGuard or Caddy's SNI router (smart-caddy sni enable)")
    sys.exit(1)

restart = set()
orig = list(pairs)
tls_todo = []
if action == "on443":
    ib = next((x for x in ibs if str(x["id"]) == arg), None)
    if not ib or not (ib["reality"] or ib["tls"]):
        print(f"inbound {arg} is neither Reality nor TLS that can share :443 (VLESS without encryption / Trojan, TCP + TLS)")
        sys.exit(1)
    if ib["tls"]:
        # TLS: the name the clients use (and the certificate is for)
        name = arg2 or ib["tls_name"]
        if not re.fullmatch(r"(?=.{1,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}", name or ""):
            print(f"inbound {arg} has no server name - give the domain: reality on443 {arg} <domain>")
            sys.exit(1)
        t = f"127.0.0.1:{ib['port']}"
        have = dict(pairs).get(name)
        if have and have != t:
            print(f"{name} already goes to {have} - remove that route first")
            sys.exit(1)
        if not have:
            pairs = pairs + [(name, t)]
        # share links: the inbound's own port only exists on loopback
        if has_hosts(c):
            rs = rows(c, ib["id"])
            for r in rs:
                if r["port"] == ib["port"]:
                    tls_todo.append(("update hosts set port=443 where id=?", (r["id"],),
                                     f"link {r['address']}:{r['port']} -> {r['address']}:443 (inbound {ib['id']})"))
            tpl = c.execute("select * from hosts limit 1").fetchone()
            if not rs and tpl:
                cols = [x[1] for x in c.execute("pragma table_info(hosts)")]
                row = {}
                for k, v in zip(cols, tpl):
                    if k != "id":
                        row[k] = ("[]" if str(v).startswith("[") else "") if isinstance(v, str) else (0 if isinstance(v, int) else v)
                now = int(time.time() * 1000)
                row.update(inbound_id=ib["id"], remark=ib["remark"], address=name, port=443, security="same",
                           fingerprint="chrome", created_at=now, updated_at=now,
                           group_id="".join(random.choices(string.ascii_lowercase + string.digits, k=16)))
                row = {k: v for k, v in row.items() if k in cols}
                tls_todo.append(("insert into hosts (%s) values (%s)" % (",".join(row), ",".join("?" * len(row))),
                                 tuple(row.values()), f"link added: {name}:443 (inbound {ib['id']} had none)"))
    elif not ib["names"]:
        print(f"inbound {arg} has no server name (SNI)")
        sys.exit(1)
    if ib["listen"] not in LOOP:
        print(f"backup: {backup(db, 'x-ui.db')}")
        c.execute("update inbounds set listen='127.0.0.1' where id=?", (ib["id"],))
        c.commit()
        print(f"inbound {ib['id']} {ib['remark']}: listens on 127.0.0.1:{ib['port']} now (only :443 reaches it)")
        restart.add("x-ui")
        ibs = inbounds(c)
elif action == "off443":
    # the way back: off the router, own port open again, links on that port
    ib = next((x for x in ibs if str(x["id"]) == arg), None)
    if not ib or not (ib["reality"] or ib["tls"]):
        print(f"inbound {arg} is neither Reality nor TLS that can share :443")
        sys.exit(1)
    t = f"127.0.0.1:{ib['port']}"
    gone = [n for n, x in pairs if x == t]
    if not gone and ib["listen"] not in LOOP:
        print(f"nothing to do - inbound {arg} is not on :443")
        sys.exit(0)
    # Xray fallback rows Smart-Caddy made for these names (dest = our listener)
    fb = set()
    sdir = os.environ.get("SC_SITES_DIR", "/etc/caddy/sites.d")
    for n in gone:
        try:
            m = re.search(r"^http://" + re.escape(n) + r":(\d+)\s*\{", open(os.path.join(sdir, n + ".caddy")).read(), re.M)
        except OSError:
            m = None
        if m:
            fb.update({f"127.0.0.1:{m.group(1)}", m.group(1)})
    print(f"backup: {backup(db, 'x-ui.db')}")
    if ib["listen"] in LOOP:
        c.execute("update inbounds set listen='' where id=?", (ib["id"],))
        print(f"inbound {ib['id']} {ib['remark']}: listens on its own port {ib['port']} again (all addresses)")
    if has_hosts(c):
        for r in rows(c, ib["id"]):
            if r["port"] == 443:
                c.execute("update hosts set port=? where id=?", (ib["port"], r["id"]))
                print(f"link {r['address']}:443 -> {r['address']}:{ib['port']} (inbound {ib['id']})")
    if fb:
        if c.execute("select 1 from sqlite_master where type='table' and name='inbound_fallbacks'").fetchone():
            k = c.execute("delete from inbound_fallbacks where master_id=? and trim(dest) in (%s)"
                          % ",".join("?" * len(fb)), (ib["id"], *sorted(fb))).rowcount
        else:
            st = json.loads(c.execute("select settings from inbounds where id=?", (ib["id"],)).fetchone()[0] or "{}")
            old = st.get("fallbacks") or []
            st["fallbacks"] = [f for f in old if str(f.get("dest", "")).strip() not in fb]
            k = len(old) - len(st["fallbacks"])
            if k:
                c.execute("update inbounds set settings=? where id=?", (json.dumps(st, indent=2), ib["id"]))
        if k:
            print(f"inbound {ib['id']}: browser fallback to Caddy removed ({k} row{'s' if k > 1 else ''})")
    c.commit()
    restart.add("x-ui")
    ibs = inbounds(c)
    pairs = [(n, x) for n, x in pairs if x != t]
    off_notes = [f"removed {n} -> {t} (inbound {ib['id']})" for n in gone]
elif action not in ("sync", "check"):
    print(f"unknown action: {action}")
    sys.exit(1)

new, notes = want_pass(ibs, pairs)
todo = want_rows(c, ibs) + tls_todo
if action == "check":
    sys.exit(3 if (new != pairs or todo) else 0)
if action == "on443" and len(pairs) > len(orig):
    notes.append(f"added {pairs[-1][0]} -> {pairs[-1][1]} (inbound {arg}, TLS)")
if action == "off443":
    notes = off_notes + notes
pairs = orig

if new != pairs:
    if ROUTER == "caddy":
        if os.path.exists(envp):
            print(f"backup: {backup(envp, 'sni.conf')}")
        txt = "".join(f"{n}={t}\n" for n, t in new)
        restart.add("sni-routes")
    else:
        print(f"backup: {backup(envp, 'dnsguard.env')}")
        line = "SNI_PASS=" + ",".join(f"{n}={t}" for n, t in new)
        txt = re.sub(r"^SNI_PASS=.*$", line, txt, flags=re.M) if re.search(r"^SNI_PASS=", txt, re.M) \
            else txt.rstrip("\n") + "\n" + line + "\n"
        restart.add("dnsguard")
    with open(envp, "w") as fh:
        fh.write(txt)
for n in notes:
    print(n)
if todo:
    if "x-ui" not in restart:
        print(f"backup: {backup(db, 'x-ui.db')}")
    for sql, params, note in todo:
        c.execute(sql, params)
        print(note)
    c.commit()
if not notes and not todo and not restart:
    print("nothing to do - everything routed to Xray is on :443 already")
for u in sorted(restart):
    print(f"RESTART {u}")
PY
}

# smart-caddy xui [check|fix] - x-ui panel / subscription behind Caddy
cmd_xui() {
	[[ -r "$XUI_DB" ]] || die "no x-ui database at $XUI_DB"
	case "${1:-check}" in
		check|status) xui_doctor ;;
		fix)
			need_root xui
			info "x-ui behind Caddy: Listen IP 127.0.0.1, no own certificate where Caddy speaks plain HTTP to it, Sub URI = the site"
			xui_doctor fix ;;
		*) die "usage: $SELF_NAME xui [check|fix]" ;;
	esac
}

cmd_reality() {
	local action="${1:-status}"; [[ $# -gt 0 ]] && shift
	if [[ ! -r "$XUI_DB" ]]; then
		[[ "$action" == status ]] && { echo '{"xui": false}'; return 0; }
		die "no x-ui database at $XUI_DB"
	fi
	# DNSGuard owning :443 in front of Caddy, or Caddy's own SNI router
	local front=0 router="" store="$DNSGUARD_ENV" can=0
	if sni_mode_on; then front=1; router=caddy; store="$SNI_PASS_FILE"
	elif dnsguard_present && [[ -n "$(caddy_front_port)" ]]; then front=1; router=dnsguard
	elif sni_can_enable; then can=1; fi
	export REALITY_ROUTER="${router:-dnsguard}"
	local DNSGUARD_ENV="$store"     # reality_py reads the route store from here
	case "$action" in
		status)
			REALITY_FRONT=$front REALITY_CAN_SNI=$can reality_py status ;;
		sync|on443|off443)
			need_root reality
			local id="" check=0 out line rc=0
			local dom=""
			if [[ "$action" == off443 ]]; then
				id="${1:-}"
				[[ "$id" =~ ^[0-9]+$ ]] || die "usage: $SELF_NAME reality off443 <inbound id>"
			elif [[ "$action" == on443 ]]; then
				id="${1:-}"
				[[ "$id" =~ ^[0-9]+$ ]] || die "usage: $SELF_NAME reality on443 <inbound id> [domain]"
				[[ -n "${2:-}" && "${2:-}" != --* ]] && { dom="${2,,}"; valid_domain "$dom" || die "invalid domain: $dom"; }
			fi
			[[ " $* " == *" --check "* ]] && check=1
			[[ $front -eq 1 ]] || die "Reality on :443 needs DNSGuard in front of Caddy or Caddy's own SNI router ($SELF_NAME sni enable)"
			if [[ $check -eq 1 ]]; then
				reality_py check || return $?
				return 0
			fi
			out="$(SC_SITES_DIR="$SITES_DIR" reality_py "$action" $id $dom)" || rc=$?
			[[ $rc -eq 0 ]] || die "$out"
			while IFS= read -r line; do
				case "$line" in
					"RESTART "*) ;;
					backup:*)    dim "$line" ;;
					conflict:*)  warn "$line" ;;
					*)           ok "$line" ;;
				esac
			done <<<"$out"
			while IFS= read -r line; do
				[[ "$line" == "RESTART "* ]] || continue
				if [[ "$line" == "RESTART sni-routes" ]]; then
					cmd_sni render || true
					continue
				fi
				local _unit="${line#RESTART }"
				if [[ "$_unit" == "dnsguard" && "${SMART_CADDY_SOURCE:-}" == "panel" ]]; then
					if command -v systemd-run >/dev/null 2>&1; then
						systemd-run --quiet --no-block --on-active=1s systemctl restart dnsguard 2>/dev/null || true
					else
						nohup sh -c 'sleep 1; systemctl restart dnsguard' </dev/null >/dev/null 2>&1 &
					fi
					ok "dnsguard will reload in 1s (deferred so the panel finishes cleanly)"
				elif systemctl restart "$_unit" 2>/dev/null; then
					ok "restarted $_unit"
				else
					warn "could not restart $_unit - restart it by hand"
				fi
			done <<<"$out"
			# a TLS name now goes to Xray: its site (if any) answers browsers through a fallback
			# off443: its name is Caddy's again - the fallback listener goes
			[[ "$action" == on443 || "$action" == off443 ]] && sni_fallback_apply
			;;
		*) die "usage: $SELF_NAME reality [status|sync|on443 <inbound id> [domain]|off443 <inbound id>]" ;;
	esac
}

cmd_update() {
	need_root update
	have curl || die "curl is required to update"
	local force=0
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--force|-f) force=1; shift ;;
			*) die "unknown option: $1" ;;
		esac
	done

	hdr "Updating from the latest release"
	dim "$SELF_URL"
	local tmp; tmp="$(mktemp /tmp/smart-caddy.XXXXXX.sh)"
	curl -fsSL "$SELF_URL" -o "$tmp" \
		|| { rm -f "$tmp"; die "download failed"; }
	# Never install something we have not sanity-checked: a captive portal or
	# a 404 page would otherwise replace a working install with HTML.
	[[ -s "$tmp" ]] && bash -n "$tmp" 2>/dev/null && grep -q 'smart-caddy' "$tmp" \
		|| { rm -f "$tmp"; die "what came back is not a valid smart-caddy script"; }

	local newv; newv="$(grep -m1 '^VERSION=' "$tmp" | cut -d'"' -f2)"
	local installed="/usr/local/bin/$SELF_NAME"

	# Compare CONTENT, not the version string. Re-uploading a fixed build under
	# the same version number is normal during development, and a version-only
	# check would report "nothing to do" while serving the old code forever.
	if [[ $force -eq 0 && -f "$installed" ]] && cmp -s "$tmp" "$installed"; then
		ok "already running the published build (v$VERSION) - nothing to do"
		dim "use '--force' to reinstall it anyway"
		rm -f "$tmp"; return 0
	fi

	if [[ "$newv" == "$VERSION" ]]; then
		info "same version number (v$VERSION), but the published file differs"
		dim "updating on content, not on the version string"
	else
		ok "v$VERSION -> v${newv:-?}"
	fi
	if have sha256sum; then
		dim "new build: $(sha256sum "$tmp" | cut -c1-12)"
	fi

	install -m 0755 "$tmp" "/usr/local/bin/$SELF_NAME"
	rm -f "$tmp"
	ok "command replaced"

	# The panel source lives inside the script, so it has to be refreshed too.
	"/usr/local/bin/$SELF_NAME" install --yes >/dev/null 2>&1 \
		&& ok "panel source and system wiring refreshed" \
		|| warn "run '$SELF_NAME install' by hand to finish the update"

	hdr "Done"
	dim "$SELF_NAME doctor   check everything still looks right"
}

cmd_passwd() {
	need_root passwd
	local user="" pass="" show=0
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--user)     user="${2:?}"; shift 2 ;;
			--password) pass="${2:?}"; shift 2 ;;
			*) [[ -z "$user" ]] && { user="$1"; shift; } || die "unknown option: $1" ;;
		esac
	done

	[[ -f "$UI_PY" ]] || die "the web panel is not installed. Run: $SELF_NAME panel <domain>"
	grep -q -- '--init-auth' "$UI_PY" \
		|| die "$UI_PY is too old. Run '$SELF_NAME install' to refresh it."

	# Keep the existing username unless a new one is given.
	if [[ -z "$user" ]]; then
		user="$(python3 -c '
import json,sys
try: print(json.load(open("/etc/smart-caddy-panel.json"))["user"])
except Exception: pass' 2>/dev/null || true)"
		[[ -z "$user" ]] && user="admin"
	fi

	hdr "Panel password"
	dim "user: $user"
	if [[ -z "$pass" ]]; then
		if [[ -t 0 ]]; then
			local p2
			read -r -s -p "  New password (blank to generate one): " pass; echo
			if [[ -n "$pass" ]]; then
				read -r -s -p "  Again: " p2; echo
				[[ "$pass" == "$p2" ]] || die "the two passwords do not match"
				[[ ${#pass} -ge 8 ]] || die "use at least 8 characters"
			fi
		fi
		if [[ -z "$pass" ]]; then
			pass="$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom 2>/dev/null | head -c 20 || true)"
			[[ ${#pass} -ge 12 ]] || pass="$(openssl rand -hex 12)"
			ok "generated a random password"
		fi
	fi

	python3 "$UI_PY" --init-auth "$user" "$pass" >/dev/null \
		|| die "could not write the credentials"
	chmod 0600 /etc/smart-caddy-panel.json 2>/dev/null || true
	systemctl restart smart-caddy-ui >/dev/null 2>&1 || true
	sleep 1

	ok "password changed - every existing session was signed out"
	echo
	printf '    username: %s%s%s\n' "$C_B" "$user" "$C_OFF"
	printf '    password: %s%s%s\n' "$C_B" "$pass" "$C_OFF"
	echo
	dim "changing the password rotates the session key, so anyone already"
	dim "logged in has to sign in again"
}

# --- panel under a hidden path of a site: an ordinary route the form keeps ---
panel_route_block() {
	local base="$1" port="$2"
	printf '\n\t# route: %s*\n\thandle %s* {\n' "$base" "$base"
	printf '\t\treverse_proxy 127.0.0.1:%s {\n' "$port"
	printf '\t\t\theader_up Host {host}\n'
	printf '\t\t\theader_up X-Real-IP {client_ip}\n'
	printf '\t\t\theader_up X-Forwarded-For {client_ip}\n'
	printf '\t\t\theader_up X-Forwarded-Proto {scheme}\n'
	printf '\t\t}\n\t}\n'
}

# Drop the handle block (and its "# route:" comment) that proxies to the panel.
panel_route_strip() {
	local f="$1" port="$2" tmp; tmp=$(mktemp)
	awk -v up="reverse_proxy 127.0.0.1:${port} " '
		function braces(s,  t, o) {
			if (s ~ /^[[:space:]]*#/) return 0
			t = s; o = gsub(/\{/, "", t); t = s; return o - gsub(/\}/, "", t)
		}
		inblk {
			buf = buf ORS $0; d += braces($0); if (index($0, up)) hit = 1
			if (d <= 0) {
				if (!hit) { if (pend != "") print pend; print buf }
				inblk = 0; pend = ""; buf = ""; hit = 0
			}
			next
		}
		/^[[:space:]]*# route: / { if (pend != "") print pend; pend = $0; next }
		/^[[:space:]]*handle[[:space:]].*\{[[:space:]]*$/ { inblk = 1; buf = $0; d = braces($0); hit = 0; next }
		{ if (pend != "") { print pend; pend = "" } print }
		END { if (pend != "") print pend; if (inblk) print buf }
	' "$f" | cat -s > "$tmp" && cat "$tmp" > "$f"
	rm -f "$tmp"
}

# Put the block in $2 just before the closing brace of the first site in $1.
panel_route_insert() {
	local f="$1" blk="$2" tmp; tmp=$(mktemp)
	awk -v blk="$blk" '
		function braces(s,  t, o) {
			if (s ~ /^[[:space:]]*#/) return 0
			t = s; o = gsub(/\{/, "", t); t = s; return o - gsub(/\}/, "", t)
		}
		{
			if (!done) {
				nd = depth + braces($0)
				if (depth > 0 && nd <= 0) { while ((getline l < blk) > 0) print l; done = 1 }
				depth = nd
			}
			print
		}
	' "$f" > "$tmp" && cat "$tmp" > "$f"
	rm -f "$tmp"
}

cmd_panel() {
	need_root panel
	local sub="${1:-}"
	case "$sub" in
		remove|uninstall) shift; panel_remove "$@"; return ;;
		status)           panel_status; return ;;
	esac

	local domain="" user="admin" port="$UI_PORT_DEFAULT" pass=""
	local behind_xray=0 front_port="" base=""
	# First bare argument is the domain; everything else is a flag.
	if [[ -n "${1:-}" && "${1:0:1}" != "-" ]]; then domain="$1"; shift; fi
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--path)     base="${2:?}";            shift 2 ;;
			--user)     user="${2:?}";            shift 2 ;;
			--port)     port="${2:?}";            shift 2 ;;
			--password) pass="${2:?}";            shift 2 ;;
			--ui)       UI_SRC_OVERRIDE="${2:?}"; shift 2 ;;
			--behind-xray) behind_xray=1;         shift ;;
			--front-port)  front_port="${2:?}";   shift 2 ;;
			--yes|-y)   ASSUME_YES=1;             shift ;;
			*) die "unknown option: $1" ;;
		esac
	done

	have python3 || die "python3 is required for the web panel"

	# If something else owns both web ports on every interface, a normal :443
	# site can never bind. Offer the only arrangement that can work here.
	if [[ $behind_xray -eq 0 && -n "$(caddy_front_port)" ]]; then
		ok "a front proxy owns :443 and hands traffic to Caddy - the panel goes behind it"
	elif [[ $behind_xray -eq 0 ]]; then
		local _o443; _o443="$(port_owner 443)"
		if [[ -n "$_o443" && "$_o443" != caddy ]]; then
			warn ":443 is held by '$_o443', so Caddy cannot serve the panel there"
			if ask "Put the panel behind its fallback instead (--behind-xray)?" y; then
				behind_xray=1
			fi
		fi
	fi

	# --- ask for anything not given on the command line --------------------
	if [[ -z "$domain" ]]; then
		hdr "Web panel setup"
		[[ -n "$FRONT_IP" ]] && dim "This server answers on $FRONT_IP"
		dim "Pick a subdomain for the panel. Its A record must point here,"
		dim "with any CDN / cloud-proxy toggle switched OFF."
		echo
		while :; do
			prompt domain "Domain for the panel (e.g. caddy.example.com)"
			[[ -z "$domain" ]] && die "cancelled"
			valid_domain "$domain" && break
			warn "'$domain' is not a valid domain - try again"
		done
		prompt user "Username" "admin"
		prompt port "Local port for the panel service" "$UI_PORT_DEFAULT"
		echo
	fi
	valid_domain "$domain" || die "invalid domain: $domain"
	[[ "$port" =~ ^[0-9]+$ ]] || die "invalid port: $port"
	[[ "$user" =~ ^[A-Za-z0-9._-]+$ ]] || die "invalid username: $user"
	if [[ -n "$base" ]]; then
		base="$(clean_path "$base")"
		[[ "$base" =~ ^(/[A-Za-z0-9._~-]+)+$ ]] || die "invalid --path: $base  (e.g. /x7Kq2mP9)"
		[[ $behind_xray -eq 0 ]] || die "--path does not work with --behind-xray"
		grep -qE "^[[:space:]]*(https?://)?${domain//./\\.}(:[0-9]+)?([[:space:],{]|$)" "$CADDYFILE" \
			&& die "$domain is a block in $CADDYFILE - move it into $SITES_DIR first:
       $SELF_NAME import $domain"
	fi

	local src
	if ! src="$(find_ui_source)"; then
		warn "could not obtain the panel source. Paths checked:"
		ui_report
		dim "This build has no embedded copy either - re-download smart_caddy.sh,"
		dim "or point at the .py directly:"
		dim "    $SELF_NAME panel $domain --ui /path/to/smart_caddy_ui.py"
		die "web panel source missing"
	fi
	case "$src" in
		/tmp/smart-caddy-ui.*) ok "panel source: embedded in this script" ;;
		*)                     ok "panel source: $src" ;;
	esac

	hdr "1/6  Installing the panel"
	mkdir -p "$(dirname "$UI_PY")"
	# find_ui_source can hand back $UI_PY itself, or a temp file holding the
	# embedded payload. Copying a file onto itself is an error, so check first.
	if [[ "$(readlink -f "$src")" != "$(readlink -f "$UI_PY" 2>/dev/null || echo /nonexistent)" ]]; then
		install -m 0755 "$src" "$UI_PY"
		ok "installed -> $UI_PY"
	else
		chmod 0755 "$UI_PY"
		ok "already present at $UI_PY"
	fi
	case "$src" in /tmp/smart-caddy-ui.*.py) rm -f "$src" ;; esac

	# Credentials BEFORE the service. The panel refuses to start without them,
	# so starting first means systemd restart-loops on a failure that is really
	# just "we have not written the password yet".
	hdr "2/6  Credentials"
	if [[ -z "$pass" ]]; then
		# tr is killed by SIGPIPE when head has had enough; with pipefail that
		# reads as failure and set -e would abort here.
		pass="$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom 2>/dev/null | head -c 20 || true)"
		[[ ${#pass} -ge 12 ]] || pass="$(openssl rand -hex 12)"
		ok "generated a random password"
	fi
	if ! grep -q -- '--init-auth' "$UI_PY"; then
		die "the installed panel at $UI_PY is older than this script and cannot
       set credentials. Re-run 'install' to refresh it."
	fi
	# The panel hashes and stores this itself (PBKDF2), so the plaintext never
	# reaches a config file and the login is a real form, not the browser's
	# native credential box.
	python3 "$UI_PY" --init-auth "$user" "$pass" >/dev/null \
		|| die "could not write the panel credentials"
	chmod 0600 /etc/smart-caddy-panel.json 2>/dev/null || true
	ok "credentials stored (PBKDF2, /etc/smart-caddy-panel.json, mode 0600)"

	hdr "3/6  Service"
	cat > "$UI_UNIT" <<-EOF
		[Unit]
		Description=smart-caddy web panel
		After=network.target caddy.service
		StartLimitIntervalSec=60
		StartLimitBurst=5

		[Service]
		Type=simple
		Environment=SMART_CADDY_UI_HOST=127.0.0.1
		Environment=SMART_CADDY_UI_PORT=${port}
		Environment=SMART_CADDY_UI_BASE=${base}
		ExecStart=$(command -v python3) ${UI_PY}
		Restart=on-failure
		RestartSec=3
		# It edits /etc/caddy and reloads the service, so it needs root -
		# but it only ever listens on loopback.
		User=root
		NoNewPrivileges=yes
		ProtectHome=yes
		PrivateTmp=yes

		[Install]
		WantedBy=multi-user.target
	EOF
	systemctl daemon-reload
	systemctl reset-failed smart-caddy-ui >/dev/null 2>&1 || true
	systemctl enable smart-caddy-ui >/dev/null 2>&1 || true
	# restart, not start: on a re-run the old process still holds the previous
	# ui.py and the port, so 'start' would silently change nothing.
	systemctl restart smart-caddy-ui >/dev/null 2>&1 || true
	sleep 1
	if systemctl is-active --quiet smart-caddy-ui; then
		ok "service running on 127.0.0.1:${port}"
	else
		warn "the panel service did not start. Last few lines:"
		journalctl -u smart-caddy-ui -n 8 --no-pager 2>/dev/null \
			| sed 's/^/       /' >&2 || true
		die "panel service failed to start"
	fi

	if [[ $behind_xray -eq 1 ]]; then
		[[ -n "$front_port" ]] || front_port="$(pick_free_port 8200 8299)" \
			|| die "no free loopback port for the panel's front door"
		ok "front door on 127.0.0.1:${front_port} (plain HTTP, PROXY protocol v2)"
	fi

	hdr "4/6  Certificate"
	local tls_block=""
	if [[ -f "$(certbot_cert "$domain")" ]] && certbot_renew_ok "$domain"; then
		tls_block=$'\ttls '"$(certbot_cert "$domain") $(certbot_key "$domain")"
		ok "reusing the existing certbot certificate"
	else
		info "Caddy will obtain the certificate and renew it by itself"
	fi

	hdr "5/6  Caddy site"
	local f; f="$(site_file "$domain")"
	[[ -f "$f" ]] && stage_edit "$f" || stage_new "$f"

	if [[ -n "$base" ]]; then
		local blk; blk=$(mktemp)
		panel_route_block "$base" "$port" > "$blk"
		if [[ -f "$f" ]] && ! grep -q 'smart-caddy web panel - managed' "$f"; then
			# another site lives here: add the panel as one more route, keep the rest
			panel_route_strip "$f" "$port"
			panel_route_insert "$f" "$blk"
			ok "route ${base}* added to the existing site $domain"
		else
			{
				echo "# smart-caddy web panel - managed by '$SELF_NAME panel'"
				echo "$domain {"
				bind_line
				echo -e "\tencode zstd gzip"
				[[ -n "$tls_block" ]] && echo "$tls_block"
				cat "$blk"
				echo -e "\n\t# everything else\n\thandle {\n\t\trespond 404\n\t}"
				echo "}"
				if [[ -n "$(caddy_front_port)" ]] && caddy_redirects_off; then
					redirect_block "$domain"
				fi
			} > "$f"
		fi
		rm -f "$blk"
		chown "root:$(caddy_group)" "$f" 2>/dev/null || true
		chmod 0644 "$f"
		apply
		front_register "$domain"
		hdr "6/6  Done"
		ok "https://${domain}${base}/"
		echo
		printf '    username: %s%s%s\n' "$C_B" "$user" "$C_OFF"
		printf '    password: %s%s%s\n' "$C_B" "$pass" "$C_OFF"
		echo
		warn "write the password down - only a PBKDF2 hash is kept, it cannot be recovered"
		return 0
	fi

	if [[ $behind_xray -eq 1 ]]; then
		ensure_global_server_block "127.0.0.1:${front_port}"
		{
			echo "# smart-caddy web panel - managed by '$SELF_NAME panel'"
			echo "# behind an Xray fallback: Xray terminates TLS on :443 and forwards"
			echo "# here, so this listener is plain HTTP on loopback."
			echo "http://${domain}:${front_port} {"
			echo -e "\tbind 127.0.0.1"
			echo -e "\tencode zstd gzip"
			echo
			echo -e "\t# The panel handles its own login and sessions."
			echo -e "\treverse_proxy 127.0.0.1:${port} {"
			echo -e "\t\theader_up Host {host}"
			echo -e "\t\theader_up X-Real-IP {client_ip}"
			echo -e "\t\theader_up X-Forwarded-For {client_ip}"
			echo -e "\t\theader_up X-Forwarded-Proto https"
			echo -e "\t}"
			echo "}"
		} > "$f"
		chown "root:$(caddy_group)" "$f" 2>/dev/null || true
		chmod 0644 "$f"
		apply

		hdr "6/6  Done - one step left, in Xray"
		ok "https://${domain}  (once the fallback below exists)"
		echo
		printf '    %-6s %s\n' "SNI"  "$domain"
		printf '    %-6s %s\n' "ALPN" "(leave empty)"
		printf '    %-6s %s\n' "Path" "/"
		printf '    %-6s %s\n' "Dest" "127.0.0.1:${front_port}"
		printf '    %-6s %s\n' "xver" "2"
		echo
		warn "the certificate for $domain must be on the Xray inbound, not here"
		echo
		printf '    username: %s%s%s\n' "$C_B" "$user" "$C_OFF"
		printf '    password: %s%s%s\n' "$C_B" "$pass" "$C_OFF"
		echo
		warn "write the password down - only a PBKDF2 hash is kept"
		return 0
	fi

	{
		echo "# smart-caddy web panel - managed by '$SELF_NAME panel'"
		echo "$domain {"
		bind_line
		echo -e "\tencode zstd gzip"
		[[ -n "$tls_block" ]] && echo "$tls_block"
		echo
		echo -e "\t# The panel handles its own login and sessions."
		echo -e "\treverse_proxy 127.0.0.1:${port} {"
		echo -e "\t\theader_up Host {host}"
		echo -e "\t\theader_up X-Real-IP {client_ip}"
		echo -e "\t\theader_up X-Forwarded-For {client_ip}"
		echo -e "\t\theader_up X-Forwarded-Proto {scheme}"
		echo -e "\t}"
		echo "}"
		if [[ -n "$(caddy_front_port)" ]] && caddy_redirects_off; then
			redirect_block "$domain"
		fi
	} > "$f"
	chown "root:$(caddy_group)" "$f" 2>/dev/null || true
	chmod 0644 "$f"
	apply
	front_register "$domain"

	hdr "6/6  Done"
	ok "https://${domain}"
	echo
	printf '    username: %s%s%s\n' "$C_B" "$user" "$C_OFF"
	printf '    password: %s%s%s\n' "$C_B" "$pass" "$C_OFF"
	echo
	warn "write the password down - only a PBKDF2 hash is kept, it cannot be recovered"
	dim "change it later: $SELF_NAME panel $domain --password <new>"
	echo
	if [[ -n "$FRONT_IP" ]] && have dig; then
		local r; r=$(dig +short "$domain" @1.1.1.1 2>/dev/null | grep -E '^[0-9.]+$' | head -1) || true
		if [[ -z "$r" ]]; then
			warn "$domain has no A record yet - create one pointing at $FRONT_IP"
		elif [[ "$r" != "$FRONT_IP" ]]; then
			warn "$domain resolves to $r, not $FRONT_IP"
			dim "if your DNS provider has a CDN / cloud-proxy toggle, turn it OFF -"
			dim "with it on, the record returns the CDN's IP and no certificate is issued"
		else
			ok "DNS -> $r"
		fi
	fi
}

panel_status() {
	if systemctl is-active --quiet smart-caddy-ui; then
		ok "panel service running"
		dim "$(systemctl show smart-caddy-ui -p ExecStart --value)"
	else
		warn "panel service not running"
		dim "journalctl -u smart-caddy-ui -n 30 --no-pager"
	fi
	shopt -s nullglob
	local f port base
	port=$(grep -oP 'SMART_CADDY_UI_PORT=\K[0-9]+' "$UI_UNIT" 2>/dev/null || echo "$UI_PORT_DEFAULT")
	base=$(grep -oP 'SMART_CADDY_UI_BASE=\K\S+' "$UI_UNIT" 2>/dev/null || true)
	for f in "$SITES_DIR"/*.caddy; do
		grep -qE "smart-caddy web panel|reverse_proxy 127\.0\.0\.1:${port} " "$f" \
			&& ok "served at: $(basename "$f" .caddy)${base:+${base}/}"
	done
	shopt -u nullglob
}

panel_remove() {
	need_root panel
	local domain="${1:-}" port
	port=$(grep -oP 'SMART_CADDY_UI_PORT=\K[0-9]+' "$UI_UNIT" 2>/dev/null || echo "$UI_PORT_DEFAULT")
	systemctl disable --now smart-caddy-ui >/dev/null 2>&1 || true
	rm -f "$UI_UNIT"; systemctl daemon-reload
	rm -rf "$(dirname "$UI_PY")"
	ok "panel service removed"
	local f; f="$(site_file "$domain")"
	if [[ -n "$domain" && -f "$f" ]] && ! grep -q 'smart-caddy web panel - managed' "$f"; then
		stage_edit "$f"
		panel_route_strip "$f" "$port"
		apply
		ok "panel route removed from $domain (the site itself stays)"
	elif [[ -n "$domain" ]]; then
		rm -f "$f"
		apply
		ok "$domain removed from Caddy (certificate kept)"
	else
		dim "remove its domain with: $SELF_NAME del <domain>"
	fi
}

cmd_uninstall() {
	need_root uninstall
	warn "this removes the import line and the $SELF_NAME command"
	dim "your own Caddyfile blocks and all certificates are left untouched"
	ask "Continue?" n || { info "cancelled"; exit 0; }
	local bak="${CADDYFILE}.bak.$(date +%Y%m%d-%H%M%S)"; cp -p "$CADDYFILE" "$bak"
	local tmp; tmp=$(mktemp)
	grep -v -e "^import ${SITES_DIR}/\*\.caddy" -e "^# --- sites managed by" "$CADDYFILE" > "$tmp"
	write_inplace "$CADDYFILE" "$tmp"
	caddy_validate >/dev/null 2>&1 && systemctl reload caddy 2>/dev/null || true
	ok "import line removed, backup: $bak"
	dim "site files kept in $SITES_DIR"
	rm -f "/usr/local/bin/$SELF_NAME" "$CONF_FILE"
	ok "$SELF_NAME command removed"
}

# =============================================================================
usage() {
cat <<EOF
${C_B}smart-caddy v${VERSION}${C_OFF} - smart reverse proxy management for Caddy

${C_B}FIRST TIME? RUN THIS:${C_OFF}
  sudo $(self_invocation) setup

${C_B}COMMANDS${C_OFF}
  setup                                    one command: installs Caddy if
                                           needed, then asks its way through
                                           the whole thing
  install [--ip <IP>] [--email <mail>]     just the system wiring
  add <domain> <port|host:port> [opts]     add a domain (automatic TLS)
  del <domain> [--keep-cert|--purge-cert]  remove a domain
  del-cert <domain>                        remove only the certificate
  sni [status|enable|disable]              Caddy's own SNI router on :443/:80
                                           (caddy-l4), for servers without
                                           DNSGuard: lets Reality share :443
  reality [status]                         x-ui Reality inbounds and whether
                                           they share :443
  reality sync                             give every Reality on loopback its
                                           SNI_PASS line and :443 share links
  reality on443 <inbound id> [domain]      put a Reality or TLS inbound on :443:
                                           loopback, router line, :443 links;
                                           TLS also gets its browser fallback
  reality off443 <inbound id>              the way back: off the router, own
                                           port on all addresses again, links
                                           and fallback undone (backup first)
  xui [check|fix]                          x-ui panel / sub behind Caddy: check,
                                           or fix (Listen IP 127.0.0.1, no own
                                           cert where Caddy speaks plain HTTP,
                                           Sub URI) - backup first, restarts x-ui
  cert <domain> caddy                      let Caddy issue and renew the
                                           certificate instead of certbot
  renew <domain>                           get a fresh certificate right now
                                           (the old one returns if it fails)
  cert <domain> cloudflare|http           how Caddy proves the domain: a DNS
                                           record via Cloudflare (no :80/:443
                                           needed) or the normal HTTP check
  cloudflare token|module|status|clear     Cloudflare API token and Caddy's
                                           DNS module for those certificates
  list                                     list domains and certificates
  import [domain...] [--all|--list]        move sites already in the Caddyfile
         <domain> --replace                ... over a managed copy of the same domain
                                           into sites.d so they can be managed
  put <domain> <file>                      replace a site's config with your
                                           own text (validated, rolled back
                                           if Caddy rejects it)
  panel <domain> [--user u] [--port n]     install the web UI at that domain
                 [--behind-xray]           ... behind an Xray fallback instead
                 [--path /secret]          ... under a hidden path; an existing
                                           site at that domain stays as it is
  panel status | panel remove [<domain>]   check or remove the web UI
  passwd [user] [--password <p>]           change the panel password
  update [--force]                         fetch and install the latest release
  doctor                                   full diagnostic
  fixbind                                  add 'bind' to blocks missing it
  repair                                   fix file permissions and reload
  uninstall                                remove integration (certs kept)

${C_B}ADD OPTIONS${C_OFF}
  --name <text>        a label shown in the panel, e.g. "Main panel" or "Modem"
  --path <prefix>      record the app's base path (shown in 'list'); repeatable
  --route <p>=<backend> send one path to another backend, e.g.
                       --route '/dns-query/*=8000'; repeatable. The main
                       backend still gets everything else
  --replace            overwrite an existing site in place (keeps its cert,
                       and its loopback port when behind Xray)
  --strict-path        additionally refuse everything outside those prefixes.
                       Breaks apps that use the site root for websockets or
                       assets - which most admin panels do
  --behind-xray        Xray owns :443 and falls back to us. Listens on a free
                       loopback port as plain HTTP with PROXY protocol + h2c,
                       and prints the fallback row to add in x-ui
  --listen-port <n>    pick the loopback port yourself (default: first free
                       one in 8081-8199)
  --panel              preset for admin panels: implies --insecure --no-buffer
  --insecure           do not verify the backend's TLS cert (self-signed backends)
  --no-buffer          stream responses through (live stats, SSE, log tails)
  --alias <names>      more names for the same site, e.g. www.example.com (comma list)
  --no-encode          no compression (checkers that read the raw HTML, e.g. Enamad)
  --blocks-file <f>    more Caddy blocks to keep in the site file as they are
                       (an own http:// block for the site replaces the redirect)
  --host-header <v>    force the Host header sent upstream (routers want 127.0.0.1)
  --auto-cert          Caddy issues and renews the certificate itself, even
                       if certbot already has one (recommended)
  --dns-cloudflare     get the certificate through Cloudflare DNS - for names
                       Let's Encrypt cannot reach on :80/:443. Without it, a
                       failed HTTP check falls back to this by itself when a
                       Cloudflare token is set
  --certbot            use the existing certbot certificate
  --self-signed        use Caddy's internal CA (testing only)
  --no-tls             plain HTTP, no certificate
  --no-dns-check       skip the A-record check
  -y, --yes            non-interactive

${C_B}TARGETS${C_OFF}
  54321                      a port on this machine
  127.0.0.1:54321            the same, spelled out
  https://127.0.0.1:27389    a local app that serves TLS itself (+ --insecure)
  10.0.0.5:9000              a service on another machine
  /var/www/mysite            serve files from a directory
  example.com                proxy through to somebody else's site
  redirect:https://x.com     send visitors there instead
  respond:404                answer with a bare status code (e.g. around routes)

${C_B}RECIPES${C_OFF}
  ${C_DIM}# plain web app${C_OFF}
  smart-caddy add app.example.com 3000

  ${C_DIM}# x-ui / 3x-ui panel: HTTPS backend, secret base path, live traffic stats${C_OFF}
  smart-caddy add panel.example.com https://127.0.0.1:27389 \\
      --panel --path /5wSobQvUFuNy4zBUcc

  ${C_DIM}# router or modem UI behind a tunnel, insists on seeing its own Host${C_OFF}
  smart-caddy add modem.example.com 2222 --host-header 127.0.0.1

  ${C_DIM}# two apps on one domain${C_OFF}
  smart-caddy add app.example.com 3000 --path /api --path /admin

${C_B}OTHER EXAMPLES${C_OFF}
  smart-caddy install --ip 203.0.113.10
  smart-caddy del panel.example.com
  smart-caddy doctor
EOF
}

main() {
	local cmd="${1:-}"; [[ $# -gt 0 ]] && shift
	case "$cmd" in
		add|del|rm|remove|del-cert|put|cert|renew|fixbind|repair|uninstall)
			activity_begin "$cmd" "$@" ;;
		import|adopt)
			[[ " $* " == *" --list "* || " $* " == *" --json "* ]] || activity_begin "$cmd" "$@" ;;
		cloudflare)
			# never the token itself - only which action it was
			[[ "${1:-status}" == status ]] || activity_begin "$cmd" "${1:-}" ;;
		reality)
			if [[ "${1:-status}" != status && " $* " != *" --check "* ]]; then activity_begin "$cmd" "$@"; fi ;;
		sni)
			if [[ "${1:-status}" != status && "${1:-}" != render ]]; then activity_begin "$cmd" "$@"; fi ;;
		xui)
			[[ "${1:-}" == fix ]] && activity_begin "$cmd" "$@" ;;
	esac
	case "$cmd" in
		setup)             cmd_setup "$@" ;;
		install)           cmd_install "$@" ;;
		add)               cmd_add "$@" ;;
		del|rm|remove)     cmd_del "$@" ;;
		del-cert)          cmd_del_cert "$@" ;;
		list|ls)           cmd_list ;;
		import|adopt)      cmd_import "$@" ;;
		cert)              cmd_cert "$@" ;;
		renew)             cmd_renew "$@" ;;
		cloudflare|cf)     cmd_cloudflare "$@" ;;
		reality)           cmd_reality "$@" ;;
		sni)               cmd_sni "$@" ;;
		xui)               cmd_xui "$@" ;;
		put)             cmd_put "$@" ;;
		doctor|check)      cmd_doctor ;;
		panel)             cmd_panel "$@" ;;
		passwd|password)   cmd_passwd "$@" ;;
		update|upgrade)    cmd_update "$@" ;;
		fixbind)           cmd_fixbind ;;
		repair)            cmd_repair ;;
		uninstall)         cmd_uninstall ;;
		-v|--version)      echo "smart-caddy v$VERSION" ;;
		-h|--help|help)    usage ;;
		"")
			# Running the script bare almost always means "install this",
			# not "show me every flag". Offer that, and only fall back to
			# the command list once the machine is already configured.
			if install_is_complete; then
				usage
				echo
				ok "this machine is already set up ($CONF_FILE)"
				dim "$SELF_NAME list     what you have"
				dim "$SELF_NAME doctor   check it over"
				dim "$SELF_NAME setup    run setup again"
			elif [[ -r "$CONF_FILE" ]]; then
				# Settings exist but the command does not: a previous run was
				# interrupted, or installed from a source it could not copy.
				warn "this machine is half-installed"
				dim "$CONF_FILE exists, but /usr/local/bin/$SELF_NAME is missing"
				echo
				if ask "Finish the installation now?" y; then
					cmd_install --yes
					install_is_complete \
						&& { echo; ok "fixed - try:  $SELF_NAME doctor"; } \
						|| warn "still not installed; run with 'install' and read the output"
				else
					echo
					dim "later:  sudo $(self_invocation) install"
				fi
			else
				info "smart-caddy is not set up on this machine yet"
				echo
				if ask "Start setup now?" y; then
					cmd_setup
				else
					echo
					dim "when you are ready:  sudo bash $0 setup"
					dim "full command list:   bash $0 --help"
				fi
			fi
			;;
		*) die "unknown command: $cmd   (try: $0 --help)" ;;
	esac
}
main "$@"
