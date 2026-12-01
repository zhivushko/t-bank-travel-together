import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../theme/travel_theme.dart';
import '../../data/expenses_remote_data_source.dart';
import '../../data/expenses_repository.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/expense_category.dart';
import '../../domain/models/expense_member.dart';
import '../../domain/models/expense_share.dart';
import '../../domain/models/split_type.dart';
import '../../domain/utils/split_calculator.dart';
import '../../domain/utils/temp_id_generator.dart';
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
        name: initial?.payerName ?? AppStrings.you,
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

  List<ExpenseMember> get _equalParticipants =>
      widget.members.where((m) => _selectedEqualUserIds.contains(m.id)).toList();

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
          errorMessage: AppStrings.invalidParticipantShare(member.name),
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
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text(AppStrings.takePhoto),
                onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text(AppStrings.chooseFromGallery),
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
        _showMessage(AppStrings.receiptSavedOffline);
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
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  AppStrings.whoPaid,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: TravelColors.text,
                  ),
                ),
              ),
              for (final member in widget.members)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: TravelColors.secondarySurface,
                    child: Text(
                      member.name.isNotEmpty
                          ? member.name[0].toUpperCase()
                          : '?',
                      style: const TextStyle(color: TravelColors.text),
                    ),
                  ),
                  title: Text(member.name),
                  trailing: member.id == _payer.id
                      ? const Icon(Icons.check_circle, color: TravelColors.text)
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
    const sentinelNone = PlanEventRef(id: '__none__', title: '');
    final picked = await showModalBottomSheet<PlanEventRef>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  AppStrings.planEventLabel,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: TravelColors.text,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.close),
                title: const Text(AppStrings.noPlanEvent),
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
      setState(() => _splitError = AppStrings.splitAmountGreaterThanZero);
      return;
    }

    if (_splitType == SplitType.equal && _equalParticipants.isEmpty) {
      setState(() => _splitError = AppStrings.selectAtLeastOneParticipant);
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
      setState(() => _splitError = AppStrings.couldNotComputeShares);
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
      backgroundColor: TravelColors.background,
      appBar: AppBar(
        title: Text(
          widget.isEditing
              ? AppStrings.editExpenseTitle
              : AppStrings.newExpenseTitle,
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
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
              planEventTitle: _selectedEvent?.title ?? AppStrings.noPlanEvent,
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
          child: FilledButton(
            onPressed: _saving || _uploadingReceipt ? null : _submit,
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: TravelColors.text,
                    ),
                  )
                : Text(
                    widget.isEditing
                        ? AppStrings.saveChanges
                        : AppStrings.addExpense,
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
      color: TravelColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TravelRadii.card),
        side: const BorderSide(color: TravelColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: TravelColors.text,
              ),
              decoration: const InputDecoration(
                labelText: AppStrings.amountLabel,
                hintText: '0',
                suffixText: AppStrings.currencySuffix,
              ),
              validator: (value) {
                final kopecks = SplitCalculator.parseRublesToKopecks(
                  value ?? '',
                );
                if (kopecks == null || kopecks <= 0) {
                  return AppStrings.amountMustBePositive;
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: AppStrings.expenseTitleLabel,
                hintText: AppStrings.expenseTitleHint,
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return AppStrings.enterExpenseTitle;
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
                    selectedColor: TravelColors.yellow,
                    backgroundColor: TravelColors.secondarySurface,
                    side: BorderSide.none,
                    labelStyle: TextStyle(
                      fontSize: 13,
                      fontWeight: selectedCategory == category
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: TravelColors.text,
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
      color: TravelColors.surface,
      borderRadius: BorderRadius.circular(TravelRadii.card),
      child: InkWell(
        onTap: uploading ? null : onPickTap,
        borderRadius: BorderRadius.circular(TravelRadii.card),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: TravelDecorations.card(),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: TravelColors.secondarySurface,
                  borderRadius: BorderRadius.circular(TravelRadii.chip),
                ),
                child: uploading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: TravelColors.text,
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
                          ? AppStrings.uploadingReceipt
                          : hasFile
                          ? (receiptUrl != null
                                ? AppStrings.receiptUploaded
                                : AppStrings.receiptSelectedLocally)
                          : AppStrings.attachReceiptPhoto,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: TravelColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasFile
                          ? AppStrings.tapToReplacePhoto
                          : AppStrings.cameraOrGallery,
                      style: const TextStyle(
                        fontSize: 12,
                        color: TravelColors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasFile && !uploading)
                IconButton(
                  onPressed: onRemoveTap,
                  tooltip: AppStrings.removeReceiptTooltip,
                  icon: const Icon(
                    Icons.close_rounded,
                    color: TravelColors.secondaryText,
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
        borderRadius: BorderRadius.circular(TravelRadii.chip),
        child: Image.file(File(localReceiptPath!), fit: BoxFit.cover),
      );
    }
    if (receiptUrl != null && receiptUrl!.isNotEmpty) {
      return const Icon(
        Icons.receipt_long_rounded,
        color: TravelColors.success,
      );
    }
    return Icon(
      hasFile ? Icons.receipt_long_rounded : Icons.photo_camera_outlined,
      color: TravelColors.text,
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
      color: TravelColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TravelRadii.card),
        side: const BorderSide(color: TravelColors.border),
      ),
      child: Column(
        children: [
          _SelectorRow(
            label: AppStrings.payerLabel,
            value: payerName,
            onTap: onPayerTap,
          ),
          const Divider(height: 1),
          _SelectorRow(
            label: AppStrings.planEventLabel,
            value: planEventTitle,
            onTap: onEventTap,
          ),
          const Divider(height: 1),
          _SelectorRow(
            label: AppStrings.dateLabel,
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
                color: TravelColors.secondaryText,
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
                  color: TravelColors.text,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: TravelColors.secondaryText,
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
      color: TravelColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TravelRadii.card),
        side: const BorderSide(color: TravelColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: TravelColors.secondarySurface,
                borderRadius: BorderRadius.circular(TravelRadii.field),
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
                                ? TravelColors.yellow
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(
                              TravelRadii.badge,
                            ),
                          ),
                          child: Text(
                            type.label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: splitType == type
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: TravelColors.text,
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
                  activeColor: TravelColors.yellow,
                  checkColor: TravelColors.text,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    member.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: TravelColors.text,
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
                      color: TravelColors.text,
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
                            color: TravelColors.text,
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
                          decoration: const InputDecoration(
                            hintText: '0',
                            suffixText: AppStrings.currencySuffix,
                            isDense: true,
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
                      ? AppStrings.exactSplitComplete
                      : (exactValidation!.errorMessage ?? ''),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: exactValidation!.isValid
                        ? TravelColors.success
                        : TravelColors.warning,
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
                  color: TravelColors.danger,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
