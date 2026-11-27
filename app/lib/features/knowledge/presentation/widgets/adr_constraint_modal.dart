import 'package:flutter/material.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../domain/adr_model.dart';

class AdrConstraintModal extends StatefulWidget {
  final String adrTitle;
  final AdrConstraint? initialConstraint;
  final ValueChanged<AdrConstraint> onSave;

  const AdrConstraintModal({
    super.key,
    required this.adrTitle,
    this.initialConstraint,
    required this.onSave,
  });

  static Future<AdrConstraint?> show(
    BuildContext context, {
    required String adrTitle,
    AdrConstraint? initialConstraint,
  }) {
    return showDialog<AdrConstraint>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AdrConstraintModal(
        adrTitle: adrTitle,
        initialConstraint: initialConstraint,
        onSave: (constraint) => Navigator.of(ctx).pop(constraint),
      ),
    );
  }

  @override
  State<AdrConstraintModal> createState() => _AdrConstraintModalState();
}

class _AdrConstraintModalState extends State<AdrConstraintModal> {
  final _formKey = GlobalKey<FormState>();
  late ConstraintType _selectedType;
  late EnforcementMode _enforcementMode;
  late TextEditingController _nameController;
  late TextEditingController _sourceController;
  late TextEditingController _targetController;
  late TextEditingController _mediatorController;
  late TextEditingController _rationaleController;

  @override
  void initState() {
    super.initState();
    final c = widget.initialConstraint;
    _selectedType = c?.type ?? ConstraintType.forbiddenDependency;
    _enforcementMode = c?.enforcementMode ?? EnforcementMode.enforced;
    _nameController = TextEditingController(text: c?.name ?? '');
    _sourceController = TextEditingController(text: c?.sourcePattern ?? '');
    _targetController = TextEditingController(text: c?.targetPattern ?? '');
    _mediatorController = TextEditingController(text: c?.mediatorPattern ?? '');
    _rationaleController = TextEditingController(text: c?.rationale ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _sourceController.dispose();
    _targetController.dispose();
    _mediatorController.dispose();
    _rationaleController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      final constraint = AdrConstraint(
        id: widget.initialConstraint?.id ?? UniqueKey().toString(),
        type: _selectedType,
        name: _nameController.text.trim(),
        sourcePattern: _sourceController.text.trim(),
        targetPattern: _targetController.text.trim(),
        mediatorPattern: _selectedType == ConstraintType.requiredMediator
            ? _mediatorController.text.trim()
            : null,
        enforcementMode: _enforcementMode,
        rationale: _rationaleController.text.trim(),
      );
      widget.onSave(constraint);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF181816),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFF2D2D28)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD97706).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.rule_rounded,
                          color: Color(0xFFD97706), size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.initialConstraint == null
                                ? 'Attach Formal Constraint'
                                : 'Edit Constraint',
                            style: AppTextStyles.instrumentSerif(
                              fontSize: 20,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            'ADR: ${widget.adrTitle}',
                            style: AppTextStyles.inter(
                              fontSize: 12,
                              color: const Color(0xFF9E9E94),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Color(0xFF9E9E94)),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const Divider(color: Color(0xFF2D2D28), height: 28),

                // Scrollable Form Fields
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                      // Constraint Type Dropdown
                      _buildLabel('CONSTRAINT TYPE'),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF22221F),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF2D2D28)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<ConstraintType>(
                            value: _selectedType,
                            isExpanded: true,
                            dropdownColor: const Color(0xFF22221F),
                            items: ConstraintType.values.map((type) {
                              return DropdownMenuItem(
                                value: type,
                                child: Text(
                                  type.displayName,
                                  style: AppTextStyles.inter(
                                    fontSize: 13,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _selectedType = val);
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Name
                      _buildLabel('RULE IDENTIFIER / NAME'),
                      const SizedBox(height: 6),
                      _buildTextField(
                        controller: _nameController,
                        hintText: 'e.g. no-direct-db-access-from-ui',
                        validator: (v) =>
                            v == null || v.isEmpty ? 'Name is required' : null,
                      ),
                      const SizedBox(height: 16),

                      // Source Pattern
                      _buildLabel('SOURCE PATTERN (GLOB / REGEX)'),
                      const SizedBox(height: 6),
                      _buildTextField(
                        controller: _sourceController,
                        hintText: 'e.g. app/lib/screens/**',
                        validator: (v) => v == null || v.isEmpty
                            ? 'Source pattern is required'
                            : null,
                      ),
                      const SizedBox(height: 16),

                      // Target Pattern
                      _buildLabel('TARGET PATTERN (FORBIDDEN / BOUNDARY)'),
                      const SizedBox(height: 6),
                      _buildTextField(
                        controller: _targetController,
                        hintText: 'e.g. apps/api/src/db/**',
                        validator: (v) => v == null || v.isEmpty
                            ? 'Target pattern is required'
                            : null,
                      ),
                      const SizedBox(height: 16),

                      // Mediator Pattern (if requiredMediator)
                      if (_selectedType == ConstraintType.requiredMediator) ...[
                        _buildLabel('MANDATORY MEDIATOR PATTERN'),
                        const SizedBox(height: 6),
                        _buildTextField(
                          controller: _mediatorController,
                          hintText: 'e.g. services/payment_mediator.dart',
                          validator: (v) => v == null || v.isEmpty
                              ? 'Mediator is required for REQUIRED_MEDIATOR'
                              : null,
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Enforcement Mode
                      _buildLabel('ENFORCEMENT MODE'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _buildModeChip(
                            title: 'ENFORCED (Blocks PR on violation)',
                            mode: EnforcementMode.enforced,
                            color: const Color(0xFFEF4444),
                          ),
                          const SizedBox(width: 8),
                          _buildModeChip(
                            title: 'ADVISORY (Warning only)',
                            mode: EnforcementMode.advisory,
                            color: const Color(0xFFF59E0B),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Rationale
                      _buildLabel('RATIONALE / REMEDIATION INSTRUCTION'),
                      const SizedBox(height: 6),
                      _buildTextField(
                        controller: _rationaleController,
                        hintText:
                            'Explain why this rule exists and how developers should fix it...',
                        maxLines: 3,
                        validator: (v) => v == null || v.isEmpty
                            ? 'Rationale is required'
                            : null,
                      ),
                    ],
                  ),
                ),
              ),

              const Divider(color: Color(0xFF2D2D28), height: 28),

                // Footer Buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'Cancel',
                        style: AppTextStyles.inter(
                          color: const Color(0xFF9E9E94),
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD97706),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: _submit,
                      icon: const Icon(Icons.check, size: 16),
                      label: Text(
                        'Save Constraint',
                        style: AppTextStyles.inter(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: AppTextStyles.inter(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF9E9E94),
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    String? Function(String?)? validator,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      maxLines: maxLines,
      style: AppTextStyles.inter(fontSize: 13, color: Colors.white),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: AppTextStyles.inter(
          fontSize: 13,
          color: const Color(0xFF5A5A52),
        ),
        filled: true,
        fillColor: const Color(0xFF22221F),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF2D2D28)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFD97706)),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFEF4444)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFEF4444)),
        ),
      ),
    );
  }

  Widget _buildModeChip({
    required String title,
    required EnforcementMode mode,
    required Color color,
  }) {
    final isSelected = _enforcementMode == mode;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _enforcementMode = mode),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: isSelected ? color.withValues(alpha: 0.12) : const Color(0xFF22221F),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? color : const Color(0xFF2D2D28),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isSelected ? Icons.check_circle : Icons.circle_outlined,
                size: 14,
                color: isSelected ? color : const Color(0xFF9E9E94),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  title,
                  style: AppTextStyles.inter(
                    fontSize: 11,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? Colors.white : const Color(0xFF9E9E94),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
