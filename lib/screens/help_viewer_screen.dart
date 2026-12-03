import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

class HelpViewerScreen extends StatefulWidget {
  final String helpFilePath;
  final String? targetSection;

  const HelpViewerScreen({
    super.key,
    required this.helpFilePath,
    this.targetSection,
  });

  @override
  State<HelpViewerScreen> createState() => _HelpViewerScreenState();
}

class _HelpViewerScreenState extends State<HelpViewerScreen> {
  final ScrollController _scrollController = ScrollController();
  late final Future<String> _contentFuture;
  bool _didAutoScroll = false;

  @override
  void initState() {
    super.initState();
    _contentFuture = _loadHelpContent();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<String> _loadHelpContent() async {
    try {
      return await rootBundle.loadString(widget.helpFilePath);
    } catch (e) {
      return '### Ошибка\nНе удалось загрузить файл справки.';
    }
  }

  Element? _findRichTextElement(BuildContext root, String query) {
    Element? found;
    void visitor(Element el) {
      if (found != null) return;
      final w = el.widget;
      if (w is RichText) {
        final plain = w.text.toPlainText().trim().toLowerCase();
        if (plain.startsWith(query) || plain.contains(query)) {
          found = el;
          return;
        }
      }
      el.visitChildren(visitor);
    }

    root.visitChildElements(visitor);
    return found;
  }

  void _scheduleScrollToTarget(String markdown) {
    if (_didAutoScroll ||
        widget.targetSection == null ||
        widget.targetSection!.isEmpty) {
      return;
    }
    _didAutoScroll = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final query = widget.targetSection!.trim().toLowerCase();
      final targetEl = _findRichTextElement(context, query);
      if (targetEl == null) return;

      Scrollable.ensureVisible(
        targetEl,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        alignment: 0.05,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Справка'),
      ),
      body: FutureBuilder<String>(
        future: _contentFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          } else if (snapshot.hasError) {
            return const Center(child: Text('Ошибка загрузки справки'));
          } else if (snapshot.hasData) {
            _scheduleScrollToTarget(snapshot.data!);
            return SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.all(16.0),
              child: MarkdownBody(
                data: snapshot.data!,
              ),
            );
          } else {
            return const Center(child: Text('Нет данных'));
          }
        },
      ),
    );
  }
}
