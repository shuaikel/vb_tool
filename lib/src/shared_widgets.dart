part of '../main.dart';

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.icon,
    this.trailing,
    this.fillChild = false,
    super.key,
  });

  final String title;
  final Widget child;
  final IconData? icon;
  final Widget? trailing;
  final bool fillChild;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: const Color(0xFFFFFFFF),
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: Color(0xFFE1E6ED)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF2FE),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(icon, size: 16, color: const Color(0xFF1A73E8)),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF202124),
                    ),
                  ),
                ),
                if (trailing case final Widget trailing) trailing,
              ],
            ),
            const SizedBox(height: 16),
            if (fillChild) Expanded(child: child) else child,
          ],
        ),
      ),
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.24)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF202124),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineInfo extends StatelessWidget {
  const _InlineInfo({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF3C4043)),
          ),
        ),
      ],
    );
  }
}

class VoiceSelector extends StatelessWidget {
  const VoiceSelector({
    required this.enabled,
    required this.options,
    required this.selectedIdentifier,
    required this.onChanged,
    super.key,
  });

  final bool enabled;
  final List<VoiceOption> options;
  final String selectedIdentifier;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = options.firstWhere(
      (voice) => voice.identifier == selectedIdentifier,
      orElse: () => options.first,
    );

    return MacFieldBlock(
      label: 'voice',
      icon: Icons.record_voice_over_rounded,
      helper: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _MetaChip(icon: Icons.badge_rounded, label: selected.displayName),
          _MetaChip(icon: Icons.wc_rounded, label: selected.gender),
        ],
      ),
      child: MacPopupField<String>(
        enabled: enabled,
        value: selected.identifier,
        items: options
            .map((option) => MacPopupItem(option.identifier, option.identifier))
            .toList(),
        onChanged: onChanged,
      ),
    );
  }
}

class MacFieldBlock extends StatelessWidget {
  const MacFieldBlock({
    required this.label,
    required this.child,
    this.icon,
    this.helper,
    super.key,
  });

  final String label;
  final IconData? icon;
  final Widget child;
  final Widget? helper;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MacFieldLabel(label: label, icon: icon),
        const SizedBox(height: 7),
        child,
        if (helper != null) ...[const SizedBox(height: 8), helper!],
      ],
    );
  }
}

class _MacFieldLabel extends StatelessWidget {
  const _MacFieldLabel({required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: const Color(0xFF5F6368)),
          const SizedBox(width: 6),
        ],
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: const Color(0xFF5F6368),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class MacTextField extends StatelessWidget {
  const MacTextField({
    required this.controller,
    required this.placeholder,
    this.enabled = true,
    this.minLines,
    this.maxLines = 1,
    this.keyboardType,
    this.obscureText = false,
    this.keyOverride,
    super.key,
  });

  final TextEditingController controller;
  final String placeholder;
  final bool enabled;
  final int? minLines;
  final int? maxLines;
  final TextInputType? keyboardType;
  final bool obscureText;
  final Key? keyOverride;

  @override
  Widget build(BuildContext context) {
    return CupertinoTextField(
      key: keyOverride,
      controller: controller,
      enabled: enabled,
      minLines: minLines,
      maxLines: maxLines,
      keyboardType: keyboardType,
      obscureText: obscureText,
      autocorrect: !obscureText,
      enableSuggestions: !obscureText,
      placeholder: placeholder,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF202124)),
      placeholderStyle: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF8E8E93)),
      decoration: BoxDecoration(
        color: enabled ? const Color(0xFFFFFFFF) : const Color(0xFFF5F5F7),
        border: Border.all(color: const Color(0xFFD1D1D6)),
        borderRadius: BorderRadius.circular(7),
      ),
    );
  }
}

class MacButton extends StatelessWidget {
  const MacButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.filled = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final foreground = filled ? CupertinoColors.white : const Color(0xFF1A73E8);
    final background = filled
        ? const Color(0xFF1A73E8)
        : const Color(0xFFF5F5F7);
    return CupertinoButton(
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      color: onPressed == null ? const Color(0xFFE5E5EA) : background,
      borderRadius: BorderRadius.circular(7),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: foreground),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class MacPopupItem<T> {
  const MacPopupItem(this.value, this.label);

  final T value;
  final String label;
}

class MacPopupField<T> extends StatelessWidget {
  const MacPopupField({
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  final T value;
  final List<MacPopupItem<T>> items;
  final ValueChanged<T?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final selected = items.firstWhere(
      (item) => item.value == value,
      orElse: () => items.first,
    );

    return PopupMenuButton<T>(
      enabled: enabled,
      onSelected: onChanged,
      tooltip: '',
      itemBuilder: (context) {
        return [
          for (final item in items)
            PopupMenuItem<T>(value: item.value, child: Text(item.label)),
        ];
      },
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: enabled ? CupertinoColors.white : const Color(0xFFF5F5F7),
          border: Border.all(color: const Color(0xFFD1D1D6)),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                selected.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF202124),
                ),
              ),
            ),
            const Icon(
              CupertinoIcons.chevron_down,
              size: 14,
              color: Color(0xFF8E8E93),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F4),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF5F6368)),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: const Color(0xFF3C4043),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
