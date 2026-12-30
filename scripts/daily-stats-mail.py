#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""每天北京时间 10 点，把两个站点的昨日浏览数与下载数发到邮箱。

只依赖 Python 标准库。GitHub Actions 里由 .github/workflows/daily-stats-mail.yml 调用。

用法：
    python3 scripts/daily-stats-mail.py                 # 正常发日报
    python3 scripts/daily-stats-mail.py --dry-run       # 只打印，不发信
    python3 scripts/daily-stats-mail.py --date 2026-12-30
    python3 scripts/daily-stats-mail.py --fail "原因"   # 发失败告警

环境变量：
    MAIL_USER / MAIL_PASS / MAIL_TO  QQ 邮箱 SMTP 账号、授权码、收件人
    GITHUB_TOKEN / GITHUB_REPOSITORY / STATE_ISSUE  用于记录当天是否已发送
    REPORT_DATE                      可选，统计日期（默认北京时间昨天）
"""

import argparse
import json
import os
import smtplib
import ssl
import sys
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText
from email.utils import formataddr

STATS_URL = "https://ymy-ai-guide.pages.dev/api/stats"
CST = timezone(timedelta(hours=8))
API = "https://api.github.com"

SITES = [
    {
        "id": "studio",
        "name": "小焕的写歌台",
        "title": "小焕的写歌台 · Cloudflare Pages",
        "url": "https://xiaohuan-song-studio.pages.dev/",
        "note": "含 Happy Studio 区块（Mac DMG / Windows 分块下载）",
    },
    {
        "id": "happy",
        "name": "Happy Studio",
        "title": "Happy Studio · GitHub Pages",
        "url": "https://ivan666jjj.github.io/happy-studio/",
        "note": "Mac DMG + Windows GitHub Releases 下载",
    },
]

KIND_LABELS = {
    "mac": "macOS 版",
    "win": "Windows 版",
    "android": "Android 版",
    "ios": "iOS / Xcode",
    "ios-zip": "iOS Xcode 工程",
    "ios-ipa": "iOS 未签名 IPA",
    "hs-mac": "Happy Studio macOS 版",
    "hs-win": "Happy Studio Windows 版",
    "other": "其他下载",
}


def ssl_context():
    try:
        import certifi  # type: ignore
        return ssl.create_default_context(cafile=certifi.where())
    except Exception:
        return ssl.create_default_context()


def gh(path, token, method="GET", payload=None):
    url = f"{API}{path}"
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(
        url,
        data=data,
        method=method,
        headers={
            "Accept": "application/vnd.github+json",
            "Authorization": f"Bearer {token}",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "happy-studio-daily-mail",
            "Content-Type": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=30, context=ssl_context()) as resp:
        return json.loads(resp.read().decode("utf-8") or "{}")


def state_done(repo, token, issue_no, send_day):
    if not issue_no or not token:
        return False
    try:
        j = gh(f"/repos/{repo}/issues/{issue_no}", token)
        first = ((j.get("body") or "").strip().split("\n") or [""])[0].strip()
        return first == send_day
    except Exception as exc:
        print(f"warn: state read failed: {exc}", file=sys.stderr)
        return False


def state_mark(repo, token, issue_no, now):
    if not issue_no or not token:
        return
    try:
        gh(
            f"/repos/{repo}/issues/{issue_no}",
            token,
            method="PATCH",
            payload={"body": f"{now:%Y-%m-%d}\n\n最后发送：{now:%Y-%m-%d %H:%M} 北京时间"},
        )
    except Exception as exc:
        print(f"warn: state write failed: {exc}", file=sys.stderr)


def fetch_stats(site, day):
    qs = urllib.parse.urlencode({"site": site, "date": day})
    req = urllib.request.Request(
        f"{STATS_URL}?{qs}",
        headers={"Accept": "application/json", "User-Agent": "happy-studio-daily-mail"},
    )
    try:
        with urllib.request.urlopen(req, timeout=30, context=ssl_context()) as resp:
            j = json.loads(resp.read().decode("utf-8"))
        if not j.get("ok"):
            return None
        return {
            "pv": int(j.get("pv") or 0),
            "uv": int(j.get("uv") or 0),
            "dl": int(j.get("dl") or 0),
            "downloads": {str(k): int(v) for k, v in (j.get("downloads") or {}).items()},
        }
    except Exception as exc:
        print(f"warn: stats fetch failed for {site}: {exc}", file=sys.stderr)
        return None


def kind_label(k):
    return KIND_LABELS.get(k, k)


def build_text(day, now, stats):
    lines = [f"小焕的写歌台 × Happy Studio 每日统计", f"统计日期：{day}（北京时间）", ""]
    for site in SITES:
        s = stats.get(site["id"])
        lines.append(f"【{site['title']}】{site['url']}")
        if not s:
            lines.append("  统计暂不可用")
        else:
            lines.append(f"  浏览（PV）：{s['pv']} 次 · 访客（UV）：{s['uv']} 人 · 下载：{s['dl']} 次")
            if s["downloads"]:
                detail = "；".join(f"{kind_label(k)} {v}" for k, v in sorted(s["downloads"].items(), key=lambda kv: -kv[1]))
                lines.append(f"  下载明细：{detail}")
        lines.append("")
    lines.append(f"发送时间：{now:%Y-%m-%d %H:%M} 北京时间")
    return "\n".join(lines)


def build_html(day, now, stats):
    def esc(v):
        return str(v).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")

    cards = []
    for site in SITES:
        s = stats.get(site["id"])
        if s:
            if s["downloads"]:
                detail = "；".join(
                    f"{esc(kind_label(k))} {v}"
                    for k, v in sorted(s["downloads"].items(), key=lambda kv: -kv[1])
                )
            else:
                detail = "昨日没有下载记录"
            inner = (
                f"<table role='presentation' width='100%' cellpadding='0' cellspacing='0' style='margin-top:12px'>"
                f"<tr>"
                f"<td style='width:33%;padding:10px 12px;background:#f6f7f9;border-radius:10px;'>"
                f"<div style='font-size:12px;color:#6b7280;'>浏览（PV）</div>"
                f"<div style='font-size:26px;font-weight:700;color:#111827;'>{s['pv']}<span style='font-size:12px;font-weight:400;color:#6b7280;'> 次</span></div></td>"
                f"<td style='width:4px;'></td>"
                f"<td style='width:33%;padding:10px 12px;background:#f6f7f9;border-radius:10px;'>"
                f"<div style='font-size:12px;color:#6b7280;'>访客（UV）</div>"
                f"<div style='font-size:26px;font-weight:700;color:#111827;'>{s['uv']}<span style='font-size:12px;font-weight:400;color:#6b7280;'> 人</span></div></td>"
                f"<td style='width:4px;'></td>"
                f"<td style='width:33%;padding:10px 12px;background:#f6f7f9;border-radius:10px;'>"
                f"<div style='font-size:12px;color:#6b7280;'>下载</div>"
                f"<div style='font-size:26px;font-weight:700;color:#111827;'>{s['dl']}<span style='font-size:12px;font-weight:400;color:#6b7280;'> 次</span></div></td>"
                f"</tr></table>"
                f"<div style='margin-top:8px;font-size:12px;color:#6b7280;'>下载明细：{detail}</div>"
            )
        else:
            inner = "<div style='margin-top:12px;padding:12px;background:#fef7e0;border-left:3px solid #f9ab00;font-size:12px;color:#6b7280;'>昨日统计暂不可用（analytics API 未返回数据）</div>"
        cards.append(
            f"<div style='margin:0 0 16px;padding:18px 20px;border:1px solid #e5e7eb;border-radius:14px;background:#ffffff;'>"
            f"<div style='font-size:16px;font-weight:700;color:#111827;'>{esc(site['title'])}</div>"
            f"<div style='margin-top:2px;font-size:12px;color:#6b7280;'>{esc(site['note'])} · "
            f"<a href='{esc(site['url'])}' style='color:#2563eb;text-decoration:none;'>{esc(site['url'])}</a></div>"
            f"{inner}</div>"
        )
    return f"""<!DOCTYPE html>
<html lang="zh-CN"><body style="margin:0;padding:24px;background:#f6f7f9;font-family:-apple-system,BlinkMacSystemFont,'PingFang SC','Microsoft YaHei',sans-serif;">
<div style="max-width:640px;margin:0 auto;background:#ffffff;border-radius:18px;padding:26px 24px 22px;border:1px solid #e5e7eb;">
  <div style="font-size:12px;letter-spacing:1px;color:#3b6bff;font-weight:700;">HAPPY STUDIO · DAILY STATS</div>
  <h1 style="margin:8px 0 6px;font-size:22px;color:#111827;">小焕的写歌台 × Happy Studio 每日统计</h1>
  <div style="font-size:13px;color:#6b7280;">统计日期：{esc(day)}（北京时间） · 昨日浏览与下载</div>
  <div style="height:16px;"></div>
  {''.join(cards)}
  <div style="margin-top:16px;padding-top:12px;border-top:1px solid #e5e7eb;font-size:11.5px;color:#9ca3af;line-height:1.7;">
    数据来源：站内匿名计数（D1，无个人标识，已过滤机器人）。每天北京时间 10:00 由 GitHub Actions 自动发送昨日数据。<br>
    发送时间：{now:%Y-%m-%d %H:%M} 北京时间
  </div>
</div>
</body></html>"""


def send_mail(user, password, to, subject, text, html):
    msg = MIMEMultipart("alternative")
    msg["From"] = formataddr(("Happy Studio 日报", user))
    msg["To"] = to
    msg["Subject"] = subject
    msg.attach(MIMEText(text, "plain", "utf-8"))
    msg.attach(MIMEText(html, "html", "utf-8"))
    with smtplib.SMTP_SSL("smtp.qq.com", 465, context=ssl_context(), timeout=45) as s:
        s.login(user, password)
        s.send_message(msg)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--date", default="")
    ap.add_argument("--fail", default="")
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()

    mail_user = os.environ.get("MAIL_USER", "").strip()
    mail_pass = os.environ.get("MAIL_PASS", "").strip()
    mail_to = (os.environ.get("MAIL_TO", "").strip() or mail_user)
    token = os.environ.get("GITHUB_TOKEN", "").strip()
    repo = os.environ.get("GITHUB_REPOSITORY", "").strip()
    state_issue = os.environ.get("STATE_ISSUE", "").strip()

    now = datetime.now(CST)
    if args.fail:
        if args.dry_run:
            print("ALERT:", args.fail)
            return
        if not (mail_user and mail_pass):
            raise SystemExit("missing MAIL_USER / MAIL_PASS")
        subject = "【Happy Studio 日报】发送失败"
        text = f"每日统计邮件没有发出去：\n{args.fail}"
        send_mail(mail_user, mail_pass, mail_to, subject, text, f"<p>{text}</p>")
        print("SENT alert")
        return

    send_day = now.strftime("%Y-%m-%d")
    report_date = args.date.strip() or os.environ.get("REPORT_DATE", "").strip()
    if not report_date:
        report_date = (now - timedelta(days=1)).strftime("%Y-%m-%d")

    if not args.force and not args.dry_run and state_done(repo, token, state_issue, send_day):
        print(f"already sent for {send_day}, skip")
        return

    stats = {s["id"]: fetch_stats(s["id"], report_date) for s in SITES}
    text = build_text(report_date, now, stats)
    html = build_html(report_date, now, stats)
    ok = sum(1 for v in stats.values() if v)
    total_pv = sum((v or {}).get("pv", 0) for v in stats.values())
    total_dl = sum((v or {}).get("dl", 0) for v in stats.values())
    subject = f"【日报】小焕写歌台 × Happy Studio · {report_date} · 浏览 {total_pv} / 下载 {total_dl}"
    if args.dry_run:
        print("SUBJECT:", subject)
        print(text)
        return
    if not (mail_user and mail_pass):
        raise SystemExit("missing MAIL_USER / MAIL_PASS")
    send_mail(mail_user, mail_pass, mail_to, subject, text, html)
    state_mark(repo, token, state_issue, now)
    print(f"SENT {subject} (sites ok: {ok}/{len(SITES)})")


if __name__ == "__main__":
    main()
