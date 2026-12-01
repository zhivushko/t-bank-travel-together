import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/expenses_remote_data_source.dart';
import '../../data/expenses_repository.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/expense_category.dart';
import '../../domain/models/expense_member.dart';
import '../../domain/models/expense_share.dart';
import '../../domain/models/split_type.dart';
import '../../domain/utils/split_calculator.dart';
import '../../domain/utils/temp_id_generator.dart';
import '../theme/expense_theme.dart';
import '../widgets/expense_ui_helpers.dart';

typedef ReceiptFilePicker = Future<String?> Function(ImageSource source);

class ExpenseFormScreen extends StatefulWidget {
  const ExpenseFormScreen({
    super.key,
    required this.tripId,
    required this.repository,
    required this.members,
    required this.currentUserId,
    this.planEvents = const [],
    this.initialExpense,
    this.pickReceiptFile,
  });

  final String tripId;
  final ExpensesRepository repository;
  final List<ExpenseMember> members;
  final String currentUserId;
  final List<PlanEventRef> planEvents;
  final Expense? initialExpense;
  final ReceiptFilePicker? pickReceiptFile;

  bool get isEditing => initialExpense != null;

  @override
  State<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends State<ExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _titleController;
  final Map<String, TextEditingController> _exactControllers = {};

  late ExpenseCategory _category;
  late ExpenseMember _payer;
  PlanEventRef? _selectedEvent;
  late DateTime _expenseDate;
  late SplitType _splitType;
  late Set<String> _selectedEqualUserIds;

  String? _receiptUrl;
  String? _localReceiptPath;
  bool _uploadingReceipt = false;
  bool _saving = false;
  String? _splitError;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialExpense;

    _amountController = TextEditingController(
      text: initial != null
          ? SplitCalculator.formatKopecksForInput(initial.amountKopecks)
          : '',
    );
    _titleController = TextEditingController(text: initial?.title ?? '');
    _category = initial?.category ?? ExpenseCategory.food;
    _expenseDate = initial?.expenseDate ?? DateTime.now();
    _splitType = initial?.splitType ?? SplitType.equal;
    _receiptUrl = initial?.receiptUrl;
    _localReceiptPath = initial?.localReceiptPath;

    _payer = _resolveInitialPayer(initial);
    _selectedEvent = _resolveInitialEvent(initial);

    if (initial != null && initial.shares.isNotEmpty) {
      _selectedEqualUserIds = initial.shares
          .where((s) => s.amountKopecks > 0)
          .map((s) => s.userId)
          .toSet();
      if (_selectedEqualUserIds.isEmpty) {
        _selectedEqualUserIds = widget.members.map((m) => m.id).toSet();
      }
    } else {
      _selectedEqualUserIds = widget.members.map((m) => m.id).toSet();
    }

    for (final member in widget.members) {
      final existingShare = initial?.shares
          .where((s) => s.userId == member.id)
          .firstOrNull;
      _exactControllers[member.id] = TextEditingController(
        text: existingShare != null && existingShare.amountKopecks > 0
            ? SplitCalculator.formatKopecksForInput(existingShare.amountKopecks)
            : '',
      );
    }

    _amountController.addListener(_onAmountOrShareChanged);
    for (final controller in _exactControllers.values) {
      controller.addListener(_onAmountOrShareChanged);
    }
  }

  ExpenseMember _resolveInitialPayer(Expense? initial) {
    if (widget.members.isEmpty) {
      return ExpenseMember(
        id: initial?.payerId ?? widget.currentUserId,
        name: initial?.payerName ?? 'Вы',
      );
    }
    final targetId = initial?.payerId ?? widget.currentUserId;
    return widget.members.firstWhere(
      (m) => m.id == targetId,
      orElse: () => widget.members.first,
    );
  }

  PlanEventRef? _resolveInitialEvent(Expense? initial) {
    if (initial == null) return null;
    for (final event in widget.planEvents) {
      if ((initial.planEventId != null && event.id == initial.planEventId) ||
          (initial.planEventClientTempId != null &&
              event.clientTempId == initial.planEventClientTempId)) {
        return event;
      }
    }
    if (initial.planEventTitle != null) {
      return PlanEventRef(
        id: initial.planEventId,
        clientTempId: initial.planEventClientTempId,
        title: initial.planEventTitle!,
      );
    }
    return null;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _titleController.dispose();
    for (final controller in _exactControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onAmountOrShareChanged() {
    setState(() {
      _splitError = null;
    });
  }

  int get _totalKopecks =>
      SplitCalculator.parseRublesToKopecks(_amountController.text) ?? 0;

  List<ExpenseMember> get _equalParticipants => widget.members
      .where((m) => _selectedEqualUserIds.contains(m.id))
      .toList();

  List<ExpenseShare> _computeCurrentShares() {
    if (_splitType == SplitType.equal) {
      final participants = _equalParticipants;
      if (participants.isEmpty) return [];
      return SplitCalculator.splitEqual(
        totalKopecks: _totalKopecks,
        participants: participants,
        priorityUserId: _payer.id,
      );
    }

    final shares = <ExpenseShare>[];
    for (final member in widget.members) {
      final kopecks =
          SplitCalculator.parseRublesToKopecks(
            _exactControllers[member.id]?.text ?? '',
          ) ??
          0;
      if (kopecks > 0) {
        shares.add(
          ExpenseShare(
            userId: member.id,
            userName: member.name,
            amountKopecks: kopecks,
          ),
        );
      }
    }
    return shares;
  }

  ExactSplitValidation _validateExactShares() {
    final map = <String, int>{};
    for (final member in widget.members) {
      final raw = _exactControllers[member.id]?.text ?? '';
      if (raw.trim().isEmpty) {
        map[member.id] = 0;
        continue;
      }
      final parsed = SplitCalculator.parseRublesToKopecks(raw);
      if (parsed == null) {
        return ExactSplitValidation(
          isValid: false,
          totalKopecks: _totalKopecks,
          allocatedKopecks: 0,
          remainingKopecks: _totalKopecks,
          errorMessage: 'Некорректная сумма у участника ${member.name}',
        );
      }
      map[member.id] = parsed;
    }
    return SplitCalculator.validateExact(
      totalKopecks: _totalKopecks,
      sharesKopecks: map,
    );
  }

  Future<void> _pickReceiptSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: ExpenseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Сделать фото'),
                onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Выбрать из галереи'),
                onTap: () =>
                    Navigator.of(sheetContext).pop(ImageSource.gallery),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (!mounted || source == null) return;

    final String? pickedPath;
    if (widget.pickReceiptFile != null) {
      pickedPath = await widget.pickReceiptFile!(source);
    } else {
      final file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
      );
      pickedPath = file?.path;
    }
    if (!mounted || pickedPath == null || pickedPath.isEmpty) return;

    setState(() {
      _localReceiptPath = pickedPath;
      _receiptUrl = null;
      _uploadingReceipt = true;
    });

    try {
      if (widget.repository.isOnline) {
        final uploaded = await widget.repository.remote.uploadReceipt(
          filePath: pickedPath,
        );
        if (!mounted) return;
        setState(() {
          _receiptUrl = uploaded.url;
        });
      }
    } on ExpensesApiException catch (e) {
      if (!mounted) return;
      if (e.isRetryableOffline) {
        _showMessage('Чек сохранён локально и загрузится при появлении сети');
      } else {
        _showMessage(e.message);
      }
    } finally {
      if (mounted) {
        setState(() {
          _uploadingReceipt = false;
        });
      }
    }
  }

  void _removeReceipt() {
    setState(() {
      _localReceiptPath = null;
      _receiptUrl = null;
    });
  }

  Future<void> _selectPayer() async {
    final selected = await showModalBottomSheet<ExpenseMember>(
      context: context,
      backgroundColor: ExpenseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Кто оплатил',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: ExpenseColors.textPrimary,
                  ),
                ),
              ),
              for (final member in widget.members)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: ExpenseColors.surfaceSecondary,
                    child: Text(
                      member.name.isNotEmpty
                          ? member.name[0].toUpperCase()
                          : '?',
                      style: const TextStyle(color: ExpenseColors.textPrimary),
                    ),
                  ),
                  title: Text(member.name),
                  trailing: member.id == _payer.id
                      ? const Icon(
                          Icons.check_circle,
                          color: ExpenseColors.textPrimary,
                        )
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(member),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (selected != null) {
      setState(() {
        _payer = selected;
      });
    }
  }

  Future<void> _selectPlanEvent() async {
    final sentinelNone = const PlanEventRef(id: '__none__', title: '');
    final picked = await showModalBottomSheet<PlanEventRef>(
      context: context,
      backgroundColor: ExpenseColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Событие плана',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: ExpenseColors.textPrimary,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.close),
                title: const Text('Без привязки'),
                trailing: _selectedEvent == null
                    ? const Icon(Icons.check_circle)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(sentinelNone),
              ),
              for (final event in widget.planEvents)
                ListTile(
                  leading: const Icon(Icons.event_outlined),
                  title: Text(event.title),
                  subtitle: event.startsAt != null
                      ? Text(ExpenseUiHelpers.formatShortDate(event.startsAt!))
                      : null,
                  trailing: _selectedEvent?.effectiveId == event.effectiveId
                      ? const Icon(Icons.check_circle)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(event),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (picked == null) return;
    setState(() {
      _selectedEvent = picked.id == '__none__' ? null : picked;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _expenseDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        _expenseDate = picked;
      });
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_totalKopecks <= 0) {
      setState(() => _splitError = 'Укажите сумму расхода больше 0 ₽');
      return;
    }

    if (_splitType == SplitType.equal && _equalParticipants.isEmpty) {
      setState(() => _splitError = 'Выберите хотя бы одного участника');
      return;
    }

    if (_splitType == SplitType.exact) {
      final validation = _validateExactShares();
      if (!validation.isValid) {
        setState(() => _splitError = validation.errorMessage);
        return;
      }
    }

    final shares = _computeCurrentShares();
    if (shares.isEmpty) {
      setState(() => _splitError = 'Не удалось рассчитать доли участников');
      return;
    }

    setState(() => _saving = true);

    try {
      final initial = widget.initialExpense;
      final expense = Expense(
        id: initial?.id,
        clientTempId:
            initial?.clientTempId ?? TempIdGenerator.generate(prefix: 'exp'),
        tripId: widget.tripId,
        title: _titleController.text.trim(),
        amountKopecks: _totalKopecks,
        category: _category,
        payerId: _payer.id,
        payerName: _payer.name,
        planEventId: _selectedEvent?.id,
        planEventClientTempId: _selectedEvent?.clientTempId,
        planEventTitle: _selectedEvent?.title,
        splitType: _splitType,
        shares: shares,
        receiptUrl: _receiptUrl,
        localReceiptPath: _localReceiptPath,
        isDisputed: initial?.isDisputed ?? false,
        disputes: initial?.disputes ?? const [],
        expenseDate: _expenseDate,
        createdAt: initial?.createdAt ?? DateTime.now(),
        isSynced: false,
      );

      final result = widget.isEditing
          ? await widget.repository.updateExpense(widget.tripId, expense)
          : await widget.repository.createExpense(widget.tripId, expense);

      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) {
        _showMessage(e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final equalShares = _splitType == SplitType.equal
        ? _computeCurrentShares()
        : const <ExpenseShare>[];
    final exactValidation = _splitType == SplitType.exact
        ? _validateExactShares()
        : null;

    return Scaffold(
      backgroundColor: ExpenseColors.background,
      appBar: AppBar(
        backgroundColor: ExpenseColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: ExpenseColors.textPrimary,
        title: Text(
          widget.isEditing ? 'Редактировать расход' : 'Новый расход',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: ExpenseColors.textPrimary,
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _MainInputsCard(
              amountController: _amountController,
              titleController: _titleController,
              selectedCategory: _category,
              onCategorySelected: (cat) => setState(() => _category = cat),
            ),
            const SizedBox(height: 12),
            _ReceiptPickerCard(
              receiptUrl: _receiptUrl,
              localReceiptPath: _localReceiptPath,
              uploading: _uploadingReceipt,
              onPickTap: _pickReceiptSource,
              onRemoveTap: _removeReceipt,
            ),
            const SizedBox(height: 12),
            _MetadataCard(
              payerName: _payer.name,
              planEventTitle: _selectedEvent?.title ?? 'Без привязки',
              dateText: ExpenseUiHelpers.formatShortDate(_expenseDate),
              onPayerTap: _selectPayer,
              onEventTap: _selectPlanEvent,
              onDateTap: _pickDate,
            ),
            const SizedBox(height: 12),
            _SplitSectionCard(
              splitType: _splitType,
              members: widget.members,
              selectedEqualUserIds: _selectedEqualUserIds,
              equalShares: equalShares,
              exactControllers: _exactControllers,
              exactValidation: exactValidation,
              splitError: _splitError,
              onSplitTypeChanged: (nextType) {
                setState(() {
                  _splitType = nextType;
                  _splitError = null;
                });
              },
              onToggleEqualMember: (memberId, selected) {
                setState(() {
                  if (selected) {
                    _selectedEqualUserIds.add(memberId);
                  } else if (_selectedEqualUserIds.length > 1) {
                    _selectedEqualUserIds.remove(memberId);
                  }
                  _splitError = null;
                });
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _saving || _uploadingReceipt ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: ExpenseColors.primaryYellow,
                foregroundColor: ExpenseColors.textPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: ExpenseColors.textPrimary,
                      ),
                    )
                  : Text(
                      widget.isEditing
                          ? 'Сохранить изменения'
                          : 'Добавить расход',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MainInputsCard extends StatelessWidget {
  const _MainInputsCard({
    required this.amountController,
    required this.titleController,
    required this.selectedCategory,
    required this.onCategorySelected,
  });

  final TextEditingController amountController;
  final TextEditingController titleController;
  final ExpenseCategory selectedCategory;
  final ValueChanged<ExpenseCategory> onCategorySelected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ExpenseColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: ExpenseColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          TextFormField(
            controller: amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: ExpenseColors.textPrimary,
            ),
            decoration: InputDecoration(
              labelText: 'Сумма, ₽',
              hintText: '0',
              suffixText: '₽',
              filled: true,
              fillColor: ExpenseColors.surfaceSecondary,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
            validator: (value) {
              final kopecks = SplitCalculator.parseRublesToKopecks(value ?? '');
              if (kopecks == null || kopecks <= 0) {
                return 'Введите сумму больше 0';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: titleController,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Название расхода',
              hintText: 'Например: Отель или Ужин',
              filled: true,
              fillColor: ExpenseColors.surfaceSecondary,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Введите название расхода';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in ExpenseCategory.values)
                ChoiceChip(
                  label: Text(category.label),
                  selected: selectedCategory == category,
                  selectedColor: ExpenseColors.primaryYellow,
                  backgroundColor: ExpenseColors.surfaceSecondary,
                  side: BorderSide.none,
                  labelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: selectedCategory == category
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: ExpenseColors.textPrimary,
                  ),
                  onSelected: (_) => onCategorySelected(category),
                ),
            ],
          ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptPickerCard extends StatelessWidget {
  const _ReceiptPickerCard({
    required this.receiptUrl,
    required this.localReceiptPath,
    required this.uploading,
    required this.onPickTap,
    required this.onRemoveTap,
  });

  final String? receiptUrl;
  final String? localReceiptPath;
  final bool uploading;
  final VoidCallback onPickTap;
  final VoidCallback onRemoveTap;

  @override
  Widget build(BuildContext context) {
    final hasFile =
        (receiptUrl != null && receiptUrl!.isNotEmpty) ||
        (localReceiptPath != null && localReceiptPath!.isNotEmpty);

    return Material(
      color: ExpenseColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: uploading ? null : onPickTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: ExpenseColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: ExpenseColors.surfaceSecondary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: uploading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: ExpenseColors.textPrimary,
                        ),
                      )
                    : _buildLeadingPreview(hasFile),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      uploading
                          ? 'Загрузка чека...'
                          : hasFile
                              ? (receiptUrl != null
                                  ? 'Чек загружен'
                                  : 'Чек выбран локально')
                              : 'Прикрепить фото чека',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ExpenseColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasFile
                          ? 'Нажмите, чтобы заменить фото'
                          : 'Камера или галерея',
                      style: const TextStyle(
                        fontSize: 12,
                        color: ExpenseColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasFile && !uploading)
                IconButton(
                  onPressed: onRemoveTap,
                  tooltip: 'Удалить чек',
                  icon: const Icon(
                    Icons.close_rounded,
                    color: ExpenseColors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeadingPreview(bool hasFile) {
    if (localReceiptPath != null &&
        localReceiptPath!.isNotEmpty &&
        File(localReceiptPath!).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.file(File(localReceiptPath!), fit: BoxFit.cover),
      );
    }
    if (receiptUrl != null && receiptUrl!.isNotEmpty) {
      return const Icon(
        Icons.receipt_long_rounded,
        color: ExpenseColors.successText,
      );
    }
    return Icon(
      hasFile ? Icons.receipt_long_rounded : Icons.photo_camera_outlined,
      color: ExpenseColors.textPrimary,
    );
  }
}

class _MetadataCard extends StatelessWidget {
  const _MetadataCard({
    required this.payerName,
    required this.planEventTitle,
    required this.dateText,
    required this.onPayerTap,
    required this.onEventTap,
    required this.onDateTap,
  });

  final String payerName;
  final String planEventTitle;
  final String dateText;
  final VoidCallback onPayerTap;
  final VoidCallback onEventTap;
  final VoidCallback onDateTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ExpenseColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: ExpenseColors.border),
      ),
      child: Column(
        children: [
          _SelectorRow(
            label: 'Плательщик',
            value: payerName,
            onTap: onPayerTap,
          ),
          const Divider(height: 1),
          _SelectorRow(
            label: 'Событие плана',
            value: planEventTitle,
            onTap: onEventTap,
          ),
          const Divider(height: 1),
          _SelectorRow(
            label: 'Дата',
            value: dateText,
            onTap: onDateTap,
          ),
        ],
      ),
    );
  }
}

class _SelectorRow extends StatelessWidget {
  const _SelectorRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 15,
                color: ExpenseColors.textSecondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: ExpenseColors.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: ExpenseColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitSectionCard extends StatelessWidget {
  const _SplitSectionCard({
    required this.splitType,
    required this.members,
    required this.selectedEqualUserIds,
    required this.equalShares,
    required this.exactControllers,
    required this.exactValidation,
    required this.splitError,
    required this.onSplitTypeChanged,
    required this.onToggleEqualMember,
  });

  final SplitType splitType;
  final List<ExpenseMember> members;
  final Set<String> selectedEqualUserIds;
  final List<ExpenseShare> equalShares;
  final Map<String, TextEditingController> exactControllers;
  final ExactSplitValidation? exactValidation;
  final String? splitError;
  final ValueChanged<SplitType> onSplitTypeChanged;
  final void Function(String memberId, bool selected) onToggleEqualMember;

  @override
  Widget build(BuildContext context) {
    final shareByUserId = {
      for (final share in equalShares) share.userId: share.amountKopecks,
    };

    return Material(
      color: ExpenseColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: ExpenseColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: ExpenseColors.surfaceSecondary,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                for (final type in SplitType.values)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => onSplitTypeChanged(type),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: splitType == type
                              ? ExpenseColors.primaryYellow
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          type.label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: splitType == type
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: ExpenseColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (splitType == SplitType.equal)
            for (final member in members)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: selectedEqualUserIds.contains(member.id),
                activeColor: ExpenseColors.primaryYellow,
                checkColor: ExpenseColors.textPrimary,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  member.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: ExpenseColors.textPrimary,
                  ),
                ),
                secondary: Text(
                  selectedEqualUserIds.contains(member.id)
                      ? SplitCalculator.formatKopecks(
                          shareByUserId[member.id] ?? 0,
                        )
                      : '0 ₽',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: ExpenseColors.textPrimary,
                  ),
                ),
                onChanged: (checked) {
                  if (checked != null) {
                    onToggleEqualMember(member.id, checked);
                  }
                },
              )
          else ...[
            for (final member in members) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        member.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: ExpenseColors.textPrimary,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 130,
                      child: TextField(
                        key: ValueKey('exact_${member.id}'),
                        controller: exactControllers[member.id],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textAlign: TextAlign.end,
                        decoration: InputDecoration(
                          hintText: '0',
                          suffixText: '₽',
                          isDense: true,
                          filled: true,
                          fillColor: ExpenseColors.surfaceSecondary,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (exactValidation != null) ...[
              const SizedBox(height: 10),
              Text(
                exactValidation!.isValid
                    ? 'Сумма распределена полностью'
                    : (exactValidation!.errorMessage ?? ''),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: exactValidation!.isValid
                      ? ExpenseColors.successText
                      : ExpenseColors.disputeText,
                ),
              ),
            ],
          ],
          if (splitError != null) ...[
            const SizedBox(height: 8),
            Text(
              splitError!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: ExpenseColors.dangerText,
              ),
            ),
          ],
          ],
        ),
      ),
    );
  }
}
