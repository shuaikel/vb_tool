part of '../main.dart';

enum _DeskTab {
  build('打包', CupertinoIcons.archivebox),
  publish('发布', CupertinoIcons.cloud_upload),
  backup('备份与回滚', CupertinoIcons.clock),
  tools('维护工具', CupertinoIcons.wrench),
  settings('环境设置', CupertinoIcons.slider_horizontal_3);

  const _DeskTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

const _deskInk = Color(0xff1d1d1f);
const _deskSecondary = Color(0xff55565b);
const _deskBlue = Color(0xff0066cc);
const _deskLine = Color(0xffd9dade);
const _deskCanvas = Color(0xfff5f5f7);
const _deskSidebar = Color(0xffeeeef0);

class _ScopeCard extends StatelessWidget {
  const _ScopeCard(this.scope, this.selected, this.onTap);
  final CppetBuildScope scope;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final icon = switch (scope) {
      CppetBuildScope.staticWeb => CupertinoIcons.globe,
      CppetBuildScope.bridge => CupertinoIcons.rectangle_stack,
      CppetBuildScope.full => CupertinoIcons.cube_box,
    };
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(9),
      side: BorderSide(color: selected ? _deskBlue : _deskLine),
    );
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: Material(
        color: selected ? const Color(0xffeff6ff) : Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected ? _deskBlue : _deskSecondary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    scope == CppetBuildScope.bridge ? 'Bridge 后端' : scope.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: _deskInk,
                    ),
                  ),
                ),
                if (selected)
                  const Padding(
                    padding: EdgeInsets.only(left: 4),
                    child: Icon(
                      CupertinoIcons.check_mark,
                      size: 14,
                      color: _deskBlue,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeskSurface extends StatelessWidget {
  const _DeskSurface({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: _deskLine),
    ),
    child: Padding(padding: const EdgeInsets.all(20), child: child),
  );
}
