import 'package:flutter/widgets.dart';

/// Has the name of a page of another file, on purpose.
class LeakyPage extends StatefulWidget {
  const LeakyPage({super.key, required this.holder});

  final List<Object> holder;

  @override
  State<LeakyPage> createState() => _LeakyPageState();
}

class _LeakyPageState extends State<LeakyPage> {
  @override
  void initState() {
    super.initState();
    widget.holder.add(this);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
