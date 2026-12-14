import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'settings_kit.dart';
import '../home/home_palette.dart';

import '../../core/constants/categories.dart';
import '../../data/db/database_helper.dart';
import '../../data/repositories/account_book_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/services/ai_service.dart';
import '../../data/services/auto_record_service.dart';
import '../../data/services/image_pick_service.dart';
import '../../data/services/screenshot_ai_service.dart';

/// 截图 AI 识别记账（独立功能页）。
///
/// 与无障碍自动记账内的「AI 智能匹配」互不耦合：
/// 这里由用户主动选/截一张支付结果图，交给多模态模型识别文字并生成账单，
/// 复核金额、商户、分类后确认入账；截图作为账单图片一并保存。
class ScreenshotAiRecordPage extends StatefulWidget {
  const ScreenshotAiRecordPage({super.key});

  @override
  State<ScreenshotAiRecordPage> createState() => _ScreenshotAiRecordPageState();
}

class _ScreenshotAiRecordPageState extends State<ScreenshotAiRecordPage> {
  String? _imagePath;
  ScreenshotBill? _bill;
  bool _busy = false;
  bool _saving = false;
  String? _error;
  bool _showTextFallback = false;

  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _merchantCtrl = TextEditingController();
  final TextEditingController _textCtrl = TextEditingController();
  String _categoryKey = 'other_expense';

  @override
  void dispose() {
    if (!_saving && _imagePath != null) {
      unawaited(ImagePickService.deleteImage(_imagePath!));
    }
    _amountCtrl.dispose();
    _merchantCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final paths =
        await ImagePickService.pickImages(single: true, onError: _hint);
    if (paths == null || paths.isEmpty) return;
    if (!mounted) {
      await ImagePickService.deleteImage(paths.first);
      return;
    }
    if (_imagePath != null) {
      unawaited(ImagePickService.deleteImage(_imagePath!));
    }
    setState(() {
      _imagePath = paths.first;
      _textCtrl.clear();
      _bill = null;
      _error = null;
      _showTextFallback = false;
    });
  }

  void _apply(ScreenshotBill bill) {
    _bill = bill;
    _showTextFallback = false;
    _amountCtrl.text = bill.amount.toStringAsFixed(2);
    _merchantCtrl.text = bill.merchant;
    _categoryKey = bill.categoryKey;
    if (bill.ocrText.isNotEmpty) _textCtrl.text = bill.ocrText;
  }

  Future<void> _recognize() async {
    final path = _imagePath;
    if (path == null) {
      _hint('请先选择一张支付截图');
      return;
    }
    if (!(await AiService.config()).usable) {
      _hint('请先在「设置 → AI 增强」开启并配置大模型');
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _bill = null;
      _error = null;
    });
    String? error;
    final bill = await ScreenshotAiService.recognize(path,
        onError: (reason) => error = reason);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (bill != null) {
        _apply(bill);
      } else {
        // 模型不支持视觉 / 调用失败 → 允许手动录入截图文字
        _showTextFallback = true;
        _error = "${error ?? '图片识别失败'}，可手动录入截图中的文字再解析";
      }
    });
  }

  Future<void> _recognizeText() async {
    if (_textCtrl.text.trim().isEmpty) {
      _hint('请先录入截图中的文字');
      return;
    }
    setState(() {
      _busy = true;
      _bill = null;
      _error = null;
    });
    final bill = await ScreenshotAiService.recognizeText(_textCtrl.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (bill != null) {
        _apply(bill);
        _error = null;
      } else {
        _error = '文字解析失败，请检查 AI 配置或稍后重试';
      }
    });
  }

  Future<void> _save() async {
    final bill = _bill;
    final path = _imagePath;
    if (bill == null || path == null) return;
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || !amount.isFinite || amount <= 0) {
      _hint('金额不合法');
      return;
    }
    setState(() => _busy = _saving = true);
    try {
      final db = await DatabaseHelper.instance.database;
      final confirmed = ScreenshotBill(
        amount: amount,
        type: bill.type,
        categoryKey: _categoryKey,
        merchant: _merchantCtrl.text.trim(),
        ocrText: bill.ocrText,
        confidence: bill.confidence,
        reason: bill.reason,
      );
      final candidate = ScreenshotAiService.toCandidate(confirmed);
      final rowId = await AutoRecordService.recordScreenshotBill(
        candidate: candidate,
        imagePath: path,
        transactions: TransactionRepository(db),
        books: AccountBookRepository(db),
      );
      if (rowId > 0) _imagePath = null;
      if (!mounted) return;
      if (rowId > 0) {
        Navigator.of(context).pop(true);
      } else {
        _hint('入账失败，请重试');
      }
    } catch (_) {
      _hint('入账失败：数据库未就绪');
    } finally {
      _saving = false;
      if (mounted) {
        setState(() => _busy = false);
      } else if (_imagePath != null) {
        await ImagePickService.deleteImage(path);
      }
    }
  }

  void _hint(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bill = _bill;
    return SettingsScreen(
      title: '截图 AI 识别记账',
      body: ListView(
        padding: settingsInsets,
        children: [
          Material(
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              color: HomePalette.tint(context),
              child: InkWell(
                  onTap: _busy ? null : _pickImage,
                  child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(children: [
                        if (_imagePath != null)
                          ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.file(File(_imagePath!),
                                  height: 220,
                                  cacheHeight: 640,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) =>
                                      const Text('无法预览，请更换截图')))
                        else ...[
                          const SizedBox(height: 14),
                          CircleAvatar(
                              radius: 34,
                              backgroundColor: HomePalette.surface(context),
                              foregroundColor: HomePalette.accent(context),
                              child: const Icon(
                                  Icons.add_photo_alternate_outlined,
                                  size: 32)),
                          const SizedBox(height: 14),
                          const Text('添加支付或收款截图',
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w700)),
                        ],
                        const SizedBox(height: 14),
                        FilledButton.icon(
                            onPressed: _busy ? null : _pickImage,
                            icon: const Icon(Icons.photo_library_outlined,
                                size: 19),
                            label: Text(_imagePath == null ? '选择截图' : '更换截图')),
                      ])))),
          const SizedBox(height: 14),
          const SettingsNotice(Icons.privacy_tip_outlined,
              '截图会发送给你配置的模型。图片识别失败时，会在本机提取文字再交给模型解析。核对金额、商户和分类后再确认入账，截图会随账单保存。'),
          if (_imagePath != null) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
                onPressed: _busy ? null : _recognize,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_awesome_outlined),
                label: Text(bill == null ? '开始识别' : '重新识别')),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            SettingsNotice(Icons.error_outline, _error!, error: true)
          ],
          if (_showTextFallback) ...<Widget>[
            const SizedBox(height: 14),
            TextField(
              controller: _textCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: '手动录入截图文字',
                hintText: '例如：付款成功 ¥30.00 收款方 星巴克咖啡',
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _busy ? null : _recognizeText,
                icon: const Icon(Icons.text_fields),
                label: const Text('用文字解析'),
              ),
            ),
          ],
          if (bill != null) ...<Widget>[
            const SizedBox(height: 16),
            SettingsGroup(children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text('识别结果',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(
                      '置信度 ${bill.confidence.toStringAsFixed(2)}'
                      '${bill.usable ? '' : '（偏低，请仔细核对）'}'
                      ' · ${_directionName(bill.type)}',
                      style: TextStyle(
                          fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                    if (bill.reason.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(bill.reason,
                          style: TextStyle(
                              fontSize: 12, color: scheme.onSurfaceVariant)),
                    ],
                    if (bill.ocrText.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      Text('识别文字：${bill.ocrText}',
                          style: TextStyle(
                              fontSize: 11, color: scheme.onSurfaceVariant)),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: '金额',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _merchantCtrl,
                      decoration: const InputDecoration(
                        labelText: '商户 / 对方',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      key: ObjectKey(bill),
                      initialValue: _categoryKey,
                      decoration: const InputDecoration(
                        labelText: '分类',
                      ),
                      items: <DropdownMenuItem<String>>[
                        for (final def in AppCategories.of(bill.type))
                          DropdownMenuItem<String>(
                            value: def.key,
                            child: Text(def.name),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _categoryKey = value);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _busy ? null : _save,
                        child: const Text('确认入账'),
                      ),
                    ),
                  ],
                ),
              )
            ]),
          ],
        ],
      ),
    );
  }

  String _directionName(int type) => type == TxType.income
      ? '收入'
      : type == TxType.transfer
          ? '转账'
          : '支出';
}
