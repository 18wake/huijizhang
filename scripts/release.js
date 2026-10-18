#!/usr/bin/env node
/**
 * 汇记账发布自动化（build_release.bat 构建完成后调用，也可单独运行）：
 *   1. 把新构建的 APK 复制到桌面（自动替换旧版安装包）
 *   2. git 提交并推送到 GitHub（仓库不存在则自动创建为公开仓库）
 *   3. 创建 GitHub Release（tag v{version}）并上传全部安装包
 *
 * 凭据：复用 Windows Git Credential Manager 中 github.com 的令牌（git credential fill），
 *       不在任何文件里保存令牌。
 *
 * 用法：
 *   node scripts/release.js               # 桌面 + git + GitHub Release 全流程
 *   node scripts/release.js --desktop-only  # 只替换桌面 APK
 *   node scripts/release.js --no-push       # 不推送 git（仍尝试创建 Release）
 */
'use strict';

const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const os = require('os');

const ROOT = path.resolve(__dirname, '..');
const REPO_NAME = 'huijizhang';
const DESKTOP = process.env.DESKTOP_DIR || path.join(os.homedir(), 'Desktop');
const args = process.argv.slice(2);
const DESKTOP_ONLY = args.includes('--desktop-only');
const NO_PUSH = args.includes('--no-push');

function log(msg) {
  console.log('[release] ' + msg);
}

function git(gitArgs, opts) {
  return execFileSync('git', gitArgs, {
    cwd: ROOT,
    encoding: 'utf8',
    stdio: ['pipe', 'pipe', 'pipe'],
    ...(opts || {}),
  });
}

function readVersion() {
  const pubspec = fs.readFileSync(path.join(ROOT, 'pubspec.yaml'), 'utf8');
  const m = pubspec.match(/^version:\s*([0-9.]+)\+(\d+)/m);
  if (!m) throw new Error('pubspec.yaml 中找不到 version: x.y.z+code');
  return { name: m[1], code: m[2] };
}

function changelogNotes(versionName) {
  try {
    const text = fs.readFileSync(path.join(ROOT, 'CHANGELOG.md'), 'utf8');
    const lines = text.split(/\r?\n/);
    const out = [];
    let hit = false;
    for (const line of lines) {
      if (/^## v/.test(line)) {
        if (hit) break;
        if (line.includes('v' + versionName)) hit = true;
        continue;
      }
      if (hit) out.push(line);
    }
    const notes = out.join('\n').trim();
    return notes || '汇记账 v' + versionName;
  } catch (_) {
    return '汇记账 v' + versionName;
  }
}

function token() {
  try {
    const out = git(['credential', 'fill'], {
      input: 'protocol=https\nhost=github.com\n\n',
    });
    const m = out.match(/password=(.+)/);
    return m ? m[1].trim() : null;
  } catch (_) {
    return null;
  }
}

/** 令牌是否带 workflow 权限（决定 .github/workflows 能否入库）。 */
async function hasWorkflowScope() {
  try {
    const res = await fetch('https://api.github.com/user', {
      headers: {
        Authorization: 'Bearer ' + token(),
        'User-Agent': 'huijizhang-release',
      },
    });
    const scopes = res.headers.get('x-oauth-scopes') || '';
    return scopes.split(',').map((s) => s.trim()).includes('workflow');
  } catch (_) {
    return false;
  }
}

async function gh(method, api, body, isRaw) {
  const t = token();
  const res = await fetch('https://api.github.com' + api, {
    method,
    headers: {
      Authorization: 'Bearer ' + t,
      Accept: 'application/vnd.github+json',
      'User-Agent': 'huijizhang-release',
      ...(body && !isRaw ? { 'Content-Type': 'application/json' } : {}),
    },
    body: isRaw ? body : body ? JSON.stringify(body) : undefined,
  });
  let data = null;
  try {
    data = isRaw ? await res.text() : await res.json();
  } catch (_) {}
  return { status: res.status, data };
}

// ───────────────────────── 1. 桌面 APK 替换 ─────────────────────────
function copyToDesktop(versionName) {
  const apkDir = path.join(ROOT, 'build', 'app', 'outputs', 'flutter-apk');
  if (!fs.existsSync(apkDir)) throw new Error('找不到构建产物目录：' + apkDir);
  const apks = fs.readdirSync(apkDir).filter((f) => f.endsWith('.apk'));
  const arm64 = apks.find((f) => f.includes('arm64'));
  if (!arm64) throw new Error('构建产物中没有 arm64 安装包');
  if (!fs.existsSync(DESKTOP)) throw new Error('桌面目录不存在：' + DESKTOP);

  // 清掉旧版（同名自动替换 + 历史版本号包一并清掉）
  for (const f of fs.readdirSync(DESKTOP)) {
    if (/^汇记账_v.+_手机版\.apk$/.test(f) || f === 'app-arm64-v8a-release.apk') {
      fs.rmSync(path.join(DESKTOP, f));
      log('删除桌面旧包：' + f);
    }
  }
  const named = '汇记账_v' + versionName + '_手机版.apk';
  fs.copyFileSync(path.join(apkDir, arm64), path.join(DESKTOP, named));
  log('桌面安装包已替换：' + named);
  fs.copyFileSync(path.join(apkDir, arm64), path.join(DESKTOP, 'app-arm64-v8a-release.apk'));
  // 只发布 release 安装包（debug 包绝不上传）
  return apks
    .filter((f) => f.endsWith('-release.apk'))
    .map((f) => path.join(apkDir, f));
}

// ───────────────────────── 2. git 提交推送 ─────────────────────────
function gitSync(includeWorkflows) {
  if (!fs.existsSync(path.join(ROOT, '.git'))) {
    git(['init', '-b', 'main']);
    log('已初始化 git 仓库（main 分支）');
  }
  try {
    git(['config', 'user.name']);
  } catch (_) {
    git(['config', 'user.name', '18wake']);
  }
  try {
    git(['config', 'user.email']);
  } catch (_) {
    git(['config', 'user.email', '18wake@users.noreply.github.com']);
  }
  if (includeWorkflows) {
    git(['add', '-A']);
  } else {
    // 令牌没有 workflow 权限时不能推送 .github/workflows/*（GitHub 会拒绝整个提交）
    git(['add', '-A', '--', '.', ':(exclude).github']);
    log('提示：令牌缺少 workflow 权限，.github/ 暂不入账（补权后手动 git add .github 并推送即可）');
  }
  try {
    git(['commit', '-m', 'release: 更新版本与安装包']);
    log('已提交本地变更');
  } catch (_) {
    log('无新变更需要提交');
  }
}

// ───────────────────────── 3. GitHub 仓库 + Release ─────────────────────────
async function githubRelease(versionName, apkPaths) {
  const t = token();
  if (!t) throw new Error('找不到 github.com 凭据（git credential fill）');
  const me = await gh('GET', '/user');
  if (me.status !== 200) throw new Error('GitHub 凭据无效：' + me.status);
  const owner = me.data.login;
  log('GitHub 账号：' + owner);

  // 确保仓库存在（不存在则创建公开仓库）
  let repo = await gh('GET', '/repos/' + owner + '/' + REPO_NAME);
  if (repo.status === 404) {
    log('创建公开仓库 ' + owner + '/' + REPO_NAME + ' …');
    repo = await gh('POST', '/user/repos', {
      name: REPO_NAME,
      description: '汇记账（HuiJiZhang）——完全离线、纯本地运行的个人记账 App，支持支付通知自动记账。',
      auto_init: false,
      private: false,
    });
    if (repo.status !== 201) {
      throw new Error('创建仓库失败：' + repo.status + ' ' + JSON.stringify(repo.data));
    }
  }
  const repoFull = owner + '/' + REPO_NAME;
  log('仓库就绪：' + repoFull + '（' + repo.data.html_url + '）');

  // 推送代码
  if (!NO_PUSH) {
    try {
      git(['remote', 'get-url', 'origin']);
    } catch (_) {
      git(['remote', 'add', 'origin', 'https://github.com/' + repoFull + '.git']);
    }
    let pushed = false;
    let rebased = false;
    for (let i = 1; i <= 3 && !pushed; i++) {
      try {
        git(['push', '-u', 'origin', 'HEAD']);
        log('代码已推送到 GitHub');
        pushed = true;
      } catch (e) {
        const msg = String(e.stderr || e.message);
        log('推送失败（第 ' + i + ' 次）：' + msg.split('\n')[0]);
        // 本地与远端分叉（如远端被别处更新过）：rebase 到远端后重推，
        // 内容相同的补丁会在 rebase 时自动消解。
        if (!rebased && /non-fast-forward|rejected|diverg/i.test(msg)) {
          rebased = true;
          try {
            git(['fetch', 'origin']);
            git(['rebase', 'origin/main']);
            log('已 rebase 到远端最新提交，准备重推');
          } catch (e2) {
            log('rebase 未成功：' + String(e2.stderr || e2.message).split('\n')[0]);
          }
          continue;
        }
        if (i < 3) {
          execFileSync('ping', ['-n', '4', '127.0.0.1'], { stdio: 'ignore' }); // 等 ~3 秒
        }
      }
    }
    if (!pushed) {
      log('提示：github.com 暂时不可达，代码未推送；下次运行本脚本会自动补推');
    }
  }

  // Release（tag 已存在则复用并替换同名资产）
  const tag = 'v' + versionName;
  const notes = changelogNotes(versionName);
  let rel = await gh('GET', '/repos/' + repoFull + '/releases/tags/' + tag);
  if (rel.status === 404) {
    rel = await gh('POST', '/repos/' + repoFull + '/releases', {
      tag_name: tag,
      name: '汇记账 ' + tag,
      body: notes,
      draft: false,
      prerelease: false,
      target_commitish: 'main',
    });
    if (rel.status !== 201) {
      throw new Error('创建 Release 失败：' + rel.status + ' ' + JSON.stringify(rel.data));
    }
    log('已创建 Release ' + tag);
  } else {
    log('Release ' + tag + ' 已存在，更新其中的安装包');
  }
  const release = rel.data;

  // 上传安装包（同名先删）
  for (const apk of apkPaths) {
    const name = path.basename(apk);
    const existing = (release.assets || []).find((a) => a.name === name);
    if (existing) {
      await gh('DELETE', '/repos/' + repoFull + '/releases/assets/' + existing.id);
    }
    const uploadBase = release.upload_url.replace('{?name,label}', '');
    const t2 = token();
    const res = await fetch(uploadBase + '?name=' + encodeURIComponent(name), {
      method: 'POST',
      headers: {
        Authorization: 'Bearer ' + t2,
        Accept: 'application/vnd.github+json',
        'User-Agent': 'huijizhang-release',
        'Content-Type': 'application/vnd.android.package-archive',
      },
      body: fs.readFileSync(apk),
    });
    if (res.status !== 201) {
      const txt = await res.text();
      throw new Error('上传 ' + name + ' 失败：' + res.status + ' ' + txt.slice(0, 200));
    }
    log('已上传安装包：' + name);
  }
  return release.html_url;
}

(async () => {
  try {
    const v = readVersion();
    log('版本：' + v.name + ' (code ' + v.code + ')');
    const apkPaths = copyToDesktop(v.name);
    if (DESKTOP_ONLY) {
      log('完成（仅桌面替换）');
      return;
    }
    gitSync(await hasWorkflowScope());
    const url = await githubRelease(v.name, apkPaths);
    log('全部完成 ✅  Release 页面：' + url);
  } catch (e) {
    console.error('[release] 失败：' + (e && e.message ? e.message : e));
    process.exit(1);
  }
})();
