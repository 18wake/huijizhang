'use strict';
// 版本自动+1 助手（build_release.bat 在构建前调用）。
// 规则（v8.0.0.1023 起）：显示版本 = v{主}.{次}.{当日迭代 NN}.{MMDD}；
// pubspec.yaml 存合法三段版本 + versionCode=YYMMDDNN；
// 同日多次迭代 NN+1（00 起），跨日 NN 归零并换当天 MMDD。
const fs = require('fs');
const path = require('path');
const ROOT = path.join(__dirname, '..');

function pad2(n) { return String(n).padStart(2, '0'); }

const pubspecPath = path.join(ROOT, 'pubspec.yaml');
let text = fs.readFileSync(pubspecPath, 'utf8');
const m = text.match(/^version:\s*([0-9.]+)\+(\d+)/m);
if (!m) throw new Error('pubspec.yaml 中找不到 version: x.y.z+code');
const baseName = m[1]; // 8.0.0（三段保持不变）
const oldCode = Number(m[2]);
const now = new Date();
const yy = now.getFullYear() % 100, mm = now.getMonth() + 1, dd = now.getDate();
let nn = 0;
if (oldCode >= 10000000) {
  const oldYy = Math.floor(oldCode / 1000000);
  const oldMmdd = Math.floor(oldCode / 100) % 10000;
  const oldNn = oldCode % 100;
  if (oldYy === yy && oldMmdd === mm * 100 + dd) nn = oldNn + 1;
}
const code = yy * 1000000 + (mm * 100 + dd) * 100 + nn;
const parts = baseName.split('.');
const display = 'v' + parts[0] + '.' + parts[1] + '.' + nn + '.' + pad2(mm) + pad2(dd);

text = text.replace(/^version:.*$/m, 'version: ' + baseName + '+' + code);
fs.writeFileSync(pubspecPath, text);

const ctrlPath = path.join(ROOT, 'lib', 'state', 'settings_controller.dart');
let ctrl = fs.readFileSync(ctrlPath, 'utf8');
ctrl = ctrl.replace(/appVersion = '[^']*'/, "appVersion = '" + display + "'");
fs.writeFileSync(ctrlPath, ctrl);

console.log('[version] 显示版本 ' + display + '（versionCode ' + code + '）');