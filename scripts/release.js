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
  const code = Number(m[2]);
  // 版本约定（v8.0.0.1023 起）：code 形如 YYMMDDNN（NN=当日迭代，MMDD=月日），
  // 显示版本 = v{主}.{次}.{NN}.{MMDD}；旧式小 code 沿用 pubspec 三段名。
  if (code >= 10000000) {
    const parts = m[1].split('.');
    const iter = code % 100;
    const mmdd = String(Math.floor(code / 100) % 10000).padStart(4, '0');
    return { name: parts[0] + '.' + parts[1] + '.' + iter + '.' + mmdd, code: m[2] };
  }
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
  const arm64 = apks.find((f) => f === 'app-arm64-v8a-release.apk') ||
    apks.find((f) => f === 'app-release.apk');
  if (!arm64) throw new Error('构建产物中没有 arm64 安装包');
  const arm64Path = path.join(apkDir, arm64);
  const entries = execFileSync('jar', ['tf', arm64Path], { encoding: 'utf8' });
  if (!entries.split(/\r?\n/).some((entry) => entry.startsWith('lib/arm64-v8a/'))) {
    throw new Error(arm64 + ' 内没有 arm64-v8a 原生库，拒绝发布');
  }
  if (/lib\/(armeabi-v7a|x86_64)\//.test(entries)) {
    throw new Error(arm64 + ' 同时包含其他 ABI，请使用 arm64-only 构建产物');
  }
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
  const standardPath = path.join(apkDir, 'app-arm64-v8a-release.apk');
  if (arm64 !== 'app-arm64-v8a-release.apk') {
    fs.copyFileSync(arm64Path, standardPath);
  }
  return [standardPath];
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

// git push 备用通道：github.com 直连不通时，用 REST API 把本地 HEAD 的内容推上去。
// 做法：逐文件上传 blob → 基于远端树建新树 → 建提交（parent=远端头）→ 更新 main 指针。
// 注意：API 提交与本地提交 sha 不同（远端历史以此为准），文件内容完全一致。
async function pushViaApi(repoFull) {
  try {
    const ref = await gh('GET', '/repos/' + repoFull + '/git/refs/heads/main');
    if (ref.status !== 200 && ref.status !== 404) return false;
    const remoteSha = ref.status === 200 ? ref.data.object.sha : null;
    let baseTree = null;
    if (remoteSha) {
      const rc = await gh('GET', '/repos/' + repoFull + '/git/commits/' + remoteSha);
      if (rc.status !== 200) return false;
      baseTree = rc.data.tree.sha;
    }
    let diffLines = null;
    if (remoteSha) {
      // 远端提交可能不在本地对象库里（git 直连不通时没 fetch 过），探测后再 diff；
      // 拿不到增量就退回整树覆盖（base_tree + 全量条目 = HEAD 的树）。
      let remoteKnown = true;
      try {
        git(['cat-file', '-e', remoteSha]);
      } catch (_) {
        remoteKnown = false;
      }
      if (remoteKnown) {
        const d = git(['diff', '--name-status', remoteSha + '..HEAD']).trim();
        if (!d) {
          log('API 推送：远端已包含本地全部内容，无需推送');
          return true;
        }
        diffLines = d.split('\n');
      }
    }
    if (!diffLines) {
      diffLines = git(['ls-tree', '-r', '--name-only', 'HEAD']).trim().split('\n').map((p) => 'A\t' + p);
    }
    const entries = [];
    for (const line of diffLines) {
      if (!line.trim()) continue;
      const [status, filePath] = line.split('\t');
      if (status === 'D') {
        entries.push({ path: filePath, mode: '100644', type: 'blob', sha: null });
        continue;
      }
      const content = execFileSync('git', ['show', 'HEAD:' + filePath], {
        cwd: ROOT,
        maxBuffer: 64 * 1024 * 1024,
      });
      const blob = await gh('POST', '/repos/' + repoFull + '/git/blobs', {
        content: content.toString('base64'),
        encoding: 'base64',
      });
      if (blob.status !== 201) {
        log('API 推送：blob 上传失败 ' + filePath + ' → ' + blob.status);
        return false;
      }
      entries.push({ path: filePath, mode: '100644', type: 'blob', sha: blob.data.sha });
    }
    const treeBody = { tree: entries };
    if (baseTree) treeBody.base_tree = baseTree;
    const tree = await gh('POST', '/repos/' + repoFull + '/git/trees', treeBody);
    if (tree.status !== 201) {
      log('API 推送：建树失败 → ' + tree.status);
      return false;
    }
    const commit = await gh('POST', '/repos/' + repoFull + '/git/commits', {
      message: 'release: 更新版本与安装包',
      tree: tree.data.sha,
      parents: remoteSha ? [remoteSha] : [],
    });
    if (commit.status !== 201) {
      log('API 推送：建提交失败 → ' + commit.status);
      return false;
    }
    const upd = remoteSha
      ? await gh('PATCH', '/repos/' + repoFull + '/git/refs/heads/main', { sha: commit.data.sha })
      : await gh('POST', '/repos/' + repoFull + '/git/refs', { ref: 'refs/heads/main', sha: commit.data.sha });
    if (upd.status !== 200 && upd.status !== 201) {
      log('API 推送：更新 main 指针失败 → ' + upd.status);
      return false;
    }
    log('已通过 GitHub API 推送 ' + entries.length + ' 个文件变更（git 直连不通时的备用通道；远端历史以此提交为准）');
    return true;
  } catch (e) {
    log('API 推送失败：' + String(e && e.message ? e.message : e).split('\n')[0]);
    return false;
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
    let realigned = false;
    for (let i = 1; i <= 3 && !pushed; i++) {
      try {
        git(['push', '-u', 'origin', 'HEAD']);
        log('代码已推送到 GitHub');
        pushed = true;
      } catch (e) {
        const msg = String(e.stderr || e.message);
        log('推送失败（第 ' + i + ' 次）：' + msg.split('\n')[0]);
        // 本地与远端历史分叉（常见于 API 通道生成的重复提交）：
        // 绝不做 rebase（会改写工作区，曾卡死在冲突里丢失现场），
        // 改用 --force-with-lease 安全对齐——仅当远端自上次读取后未变化才覆盖。
        if (!realigned && /non-fast-forward|rejected|diverg/i.test(msg)) {
          realigned = true;
          try {
            git(['fetch', 'origin']);
          } catch (_) {}
          try {
            git(['push', '--force-with-lease', 'origin', 'HEAD']);
            log('历史分叉已安全对齐（--force-with-lease），代码已推送');
            pushed = true;
          } catch (e2) {
            log('对齐推送未成功：' + String(e2.stderr || e2.message).split('\n')[0]);
          }
          continue;
        }
        if (i < 3) {
          execFileSync('ping', ['-n', '4', '127.0.0.1'], { stdio: 'ignore' }); // 等 ~3 秒
        }
      }
    }
    if (!pushed) {
      pushed = await pushViaApi(repoFull);
      if (!pushed) {
        log('提示：github.com 暂时不可达，代码未推送；下次运行本脚本会自动补推');
      }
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
