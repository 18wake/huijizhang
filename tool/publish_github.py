# -*- coding: utf-8 -*-
"""把本次版本发布到 GitHub（本机 github.com 不通，全程走 api.github.com）。

步骤：
  1. 更新私有仓库 huijizhang 的 CHANGELOG.md
  2. 把同一份日志发布到公开 Pages 仓库 18wake.github.io，供 App 匿名拉取
  3. 创建 / 复用 Release v{版本}，写入本次日志摘要
  4. 上传 arm64 APK 作为 Release Asset（多通道降级）

凭据取自 git credential manager（不落盘、不打印）。
用法：python tool/publish_github.py
"""
import base64
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APK = os.path.join(BASE, 'build', 'app', 'outputs', 'flutter-apk',
                   'app-release.apk')
CHANGELOG = os.path.join(BASE, 'CHANGELOG.md')

PRIVATE_REPO = '18wake/huijizhang'
PAGES_REPO = '18wake/18wake.github.io'
PAGES_PATH = 'huijizhang-changelog.md'
API = 'https://api.github.com'
UPLOADS = 'https://uploads.github.com'


def changelog_notes(text):
    """取 CHANGELOG 中第一个版本段落的正文（跳过一级标题与下一个版本段）。"""
    out = []
    hit = False
    for line in text.splitlines():
        if line.startswith('## v'):
            if hit:
                break
            hit = True
            continue
        if hit:
            out.append(line)
    return '\n'.join(out).strip()[:4000]


def version():
    text = open(os.path.join(BASE, 'pubspec.yaml'), encoding='utf-8').read()
    m = re.search(r'^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)', text, re.M)
    assert m, 'pubspec version 未找到'
    code = int(m.group(4))
    return 'v%s.%s.%d.%04d' % (
        m.group(1), m.group(2), code % 100, (code // 100) % 10000)


def token():
    p = subprocess.run(
        ['git', 'credential', 'fill'],
        input='protocol=https\nhost=github.com\n\n',
        text=True, capture_output=True, cwd=BASE)
    d = dict(line.split('=', 1) for line in p.stdout.splitlines()
             if '=' in line)
    assert d.get('password'), '未找到 GitHub 凭据'
    return d['password']


TOKEN = token()
HEADERS = {
    'Authorization': 'Bearer ' + TOKEN,
    'User-Agent': 'huijizhang-publish',
    'Accept': 'application/vnd.github+json',
}


def request(method, url, data=None, extra=None, timeout=30, raw=False):
    headers = dict(HEADERS)
    if extra:
        headers.update(extra)
    body = data if raw else (json.dumps(data).encode() if data is not None else None)
    req = urllib.request.Request(url, data=body, headers=headers,
                                 method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            payload = r.read()
            return r.status, (json.loads(payload) if payload and not raw else payload)
    except urllib.error.HTTPError as e:
        detail = e.read()[:300].decode('utf-8', 'replace')
        print('  HTTP %s %s' % (e.code, detail[:160]), flush=True)
        return e.code, None
    except Exception as e:  # URLError / TimeoutError / OSError
        print('  NETWORK %s: %s' % (type(e).__name__, str(e)[:80]), flush=True)
        return 0, None


def put_file(repo, path, content, message):
    status, cur = request('GET', '%s/repos/%s/contents/%s?ref=main' %
                          (API, repo, path))
    sha = cur.get('sha') if status == 200 and isinstance(cur, dict) else None
    payload = {
        'message': message,
        'content': base64.b64encode(content).decode(),
        'branch': 'main',
    }
    if sha:
        payload['sha'] = sha
    status, res = request('PUT', '%s/repos/%s/contents/%s' %
                          (API, repo, path), payload, timeout=60)
    print('PUT %s/%s -> %s' % (repo, path, status), flush=True)
    return status in (200, 201)


def ensure_release(tag, body):
    status, rel = request('GET', '%s/repos/%s/releases/tags/%s' %
                          (API, PRIVATE_REPO, tag))
    if status == 200 and isinstance(rel, dict):
        print('Release 已存在:', rel.get('html_url'), flush=True)
        return rel['id']
    payload = {
        'tag_name': tag,
        'target_commitish': 'main',
        'name': '汇记账 %s' % tag,
        'body': body,
        'draft': False,
        'prerelease': False,
    }
    status, rel = request('POST', '%s/repos/%s/releases' %
                          (API, PRIVATE_REPO), payload, timeout=40)
    print('CREATE Release -> %s' % status, flush=True)
    if status == 422:
        # tag 已存在等冲突：取回现有 Release
        _, rel = request('GET', '%s/repos/%s/releases/tags/%s' %
                         (API, PRIVATE_REPO, tag))
    if not isinstance(rel, dict) or not rel.get('id'):
        return None
    return rel['id']


def upload_asset(release_id, name, data):
    q = '?name=' + urllib.parse.quote(name)
    paths = [
        (UPLOADS, '/repos/%s/releases/%s/assets%s' %
         (PRIVATE_REPO, release_id, q), 8),
        (API, '/repos/%s/releases/%s/assets%s' %
         (PRIVATE_REPO, release_id, q), 60),
    ]
    for host, path, timeout in paths:
        print('  尝试上传 via %s ...' % host.split('//')[1], flush=True)
        status, _ = request(
            'POST', host + path, data,
            extra={'Content-Type': 'application/vnd.android.package-archive'},
            timeout=timeout, raw=True)
        if status in (200, 201):
            return True
    return False


def publish_apk_to_pages(tag, data, name):
    """uploads.github.com 不可达时的降级：把 APK 提交到公开 Pages 仓库，
    生成 https://18wake.github.io/downloads/<name> 下载链接。"""
    print('  降级：提交安装包到公开 Pages 仓库', flush=True)
    status, ref = request('GET', '%s/repos/%s/git/refs/heads/main' %
                          (API, PAGES_REPO))
    if status != 200 or not isinstance(ref, dict):
        return None
    head = ref['object']['sha']
    status, commit = request('GET', '%s/repos/%s/git/commits/%s' %
                            (API, PAGES_REPO, head))
    if status != 200:
        return None
    base_tree = commit['tree']['sha']

    status, blob = request(
        'POST', '%s/repos/%s/git/blobs' % (API, PAGES_REPO),
        {'content': base64.b64encode(data).decode(), 'encoding': 'base64'},
        timeout=180)
    if status != 201:
        return None
    status, tree = request(
        'POST', '%s/repos/%s/git/trees' % (API, PAGES_REPO),
        {'base_tree': base_tree,
         'tree': [{'path': 'downloads/' + name, 'mode': '100644',
                   'type': 'blob', 'sha': blob['sha']}]},
        timeout=60)
    if status != 201:
        return None
    status, new_commit = request(
        'POST', '%s/repos/%s/git/commits' % (API, PAGES_REPO),
        {'message': 'release: 汇记账 %s 安装包' % tag,
         'tree': tree['sha'], 'parents': [head]}, timeout=60)
    if status != 201:
        return None
    status, _ = request(
        'PATCH', '%s/repos/%s/git/refs/heads/main' % (API, PAGES_REPO),
        {'sha': new_commit['sha']}, timeout=60)
    if status != 200:
        return None
    return 'https://18wake.github.io/downloads/' + name


def patch_release_body(release_id, extra):
    status, rel = request('GET', '%s/repos/%s/releases/%s' %
                          (API, PRIVATE_REPO, release_id))
    if status != 200 or not isinstance(rel, dict):
        return False
    body = (rel.get('body') or '') + extra
    status, _ = request('PATCH', '%s/repos/%s/releases/%s' %
                        (API, PRIVATE_REPO, release_id), {'body': body})
    print('Release 说明追加下载链接 -> %s' % status, flush=True)
    return status == 200


def main():
    if not os.path.exists(APK):
        print('缺少 APK，请先运行 python tool/build_apk.py')
        return 1
    tag = version()
    changelog = open(CHANGELOG, encoding='utf-8').read()
    summary = changelog_notes(changelog)
    print('版本', tag, 'APK %.1f MB' % (os.stat(APK).st_size / 1048576),
          flush=True)

    print('[1/4] 同步私有仓库 CHANGELOG.md', flush=True)
    ok_changelog = put_file(PRIVATE_REPO, 'CHANGELOG.md',
                            changelog.encode('utf-8'),
                            'docs: 更新日志 %s' % tag)
    print('[2/4] 发布日志到公开 Pages（App 在线源）', flush=True)
    ok_pages = put_file(PAGES_REPO, PAGES_PATH,
                        changelog.encode('utf-8'),
                        'chore: 同步汇记账更新日志 %s' % tag)
    print('[3/4] 创建 Release', flush=True)
    release_id = ensure_release(tag, summary)
    print('[4/4] 上传 APK', flush=True)
    apk_bytes = open(APK, 'rb').read()
    apk_name = 'huijizhang-%s.apk' % tag
    ok_asset = False
    download_url = None
    if release_id:
        ok_asset = upload_asset(str(release_id),
                                '汇记账_%s_手机版.apk' % tag, apk_bytes)
    if not ok_asset:
        download_url = publish_apk_to_pages(tag, apk_bytes, apk_name)
        if download_url and release_id:
            patch_release_body(str(release_id),
                               '\n\n安装包下载：%s' % download_url)

    print('\nRESULT changelog=%s pages=%s release=%s asset=%s pages_apk=%s' %
          (ok_changelog, ok_pages, bool(release_id), ok_asset,
           bool(download_url)), flush=True)
    print('Release: https://github.com/%s/releases/tag/%s' %
          (PRIVATE_REPO, tag), flush=True)
    print('日志源: https://18wake.github.io/%s' % PAGES_PATH, flush=True)
    if download_url:
        print('安装包: %s' % download_url, flush=True)
    return 0 if (ok_changelog and ok_pages and release_id) else 1


if __name__ == '__main__':
    sys.exit(main())
