// widgets.dart - Reusable UI pieces: stat cards, async loader, charts, dialogs
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'api.dart';
import 'theme.dart';

String fmtDate(dynamic iso) {
  if (iso == null) return '-';
  try { return DateFormat('dd MMM yyyy').format(DateTime.parse(iso.toString())); } catch (_) { return iso.toString(); }
}

String fmtTime(dynamic iso) {
  if (iso == null) return '-';
  try { return DateFormat('hh:mm:ss a').format(DateTime.parse(iso.toString())); } catch (_) { return iso.toString(); }
}

Color pctColor(num p) => p >= 75 ? kGreen : (p >= 50 ? kAmber : kRed);

void snack(BuildContext c, String m, {bool error = false}) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? kRed : kDark, behavior: SnackBarBehavior.floating));
}

Future<bool> confirmDialog(BuildContext c, String msg) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (x) => AlertDialog(
      title: const Text('Please confirm'), content: Text(msg),
      actions: [
        TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Cancel')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: kRed), onPressed: () => Navigator.pop(x, true), child: const Text('Delete')),
      ],
    ),
  );
  return r == true;
}

class FieldSpec {
  final String key, label;
  final bool multiline, obscure;
  final TextInputType? type;
  const FieldSpec(this.key, this.label, {this.multiline = false, this.obscure = false, this.type});
}

/// Generic form dialog. Returns the entered values, or null if cancelled.
Future<Map<String, String>?> formDialog(BuildContext c, String title, List<FieldSpec> fields,
    {Map<String, dynamic>? initial}) {
  final ctrls = {for (final f in fields) f.key: TextEditingController(text: '${initial?[f.key] ?? ''}')};
  return showDialog<Map<String, String>>(
    context: c,
    builder: (x) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final f in fields)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: ctrls[f.key], obscureText: f.obscure, keyboardType: f.type,
                minLines: f.multiline ? 3 : 1, maxLines: f.multiline ? 6 : 1,
                decoration: InputDecoration(labelText: f.label),
              ),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(x), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(x, {for (final e in ctrls.entries) e.key: e.value.text.trim()}), child: const Text('Save')),
      ],
    ),
  );
}

class StatCard extends StatelessWidget {
  final IconData icon;
  final String value, label;
  final Color color;
  const StatCard({super.key, required this.icon, required this.value, required this.label, this.color = kOrange});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: color.withAlpha(30), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 22),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: kDark))),
              Text(label, style: const TextStyle(fontSize: 12, color: kGrey)),
            ]),
          ]),
        ),
      );
}

class StatGrid extends StatelessWidget {
  final List<Widget> children;
  const StatGrid(this.children, {super.key});
  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.4, children: children,
      );
}

class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  const SectionCard({super.key, required this.title, required this.child, this.trailing});
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: kDark))),
              if (trailing != null) trailing!,
            ]),
            const SizedBox(height: 14),
            child,
          ]),
        ),
      );
}

class PctChip extends StatelessWidget {
  final num value;
  const PctChip(this.value, {super.key});
  @override
  Widget build(BuildContext context) {
    final c = pctColor(value);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: c.withAlpha(30), borderRadius: BorderRadius.circular(20)),
      child: Text('$value%', style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

class EmptyState extends StatelessWidget {
  final String message;
  final IconData icon;
  const EmptyState(this.message, {super.key, this.icon = Icons.inbox_outlined});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(40),
        child: Column(children: [Icon(icon, size: 52, color: kBorder), const SizedBox(height: 8), Text(message, style: const TextStyle(color: kGrey))]),
      );
}

/// Loads data from the API with loading / error / pull-to-refresh handling.
class ApiView<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, Future<void> Function()) builder;
  const ApiView({super.key, required this.load, required this.builder});
  @override
  State<ApiView<T>> createState() => _ApiViewState<T>();
}

class _ApiViewState<T> extends State<ApiView<T>> {
  late Future<T> _f;
  @override
  void initState() { super.initState(); _f = widget.load(); }

  Future<void> _reload() async {
    final f = widget.load();
    setState(() => _f = f);
    try { await f; } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _f,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator(color: kOrange));
          if (s.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.cloud_off, size: 48, color: kGrey),
                  const SizedBox(height: 10),
                  Text(Api.I.err(s.error!), textAlign: TextAlign.center),
                  const SizedBox(height: 14),
                  FilledButton(onPressed: _reload, child: const Text('Retry')),
                ]),
              ),
            );
          }
          return RefreshIndicator(color: kOrange, onRefresh: _reload, child: widget.builder(c, s.data as T, _reload));
        },
      );
}

/// Bar chart of percentages. Each item needs a `percentage` and a label key.
class PctBarChart extends StatelessWidget {
  final List items;
  final String labelKey;
  const PctBarChart(this.items, {super.key, this.labelKey = 'code'});
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const EmptyState('No data yet');
    return SizedBox(
      height: 200,
      child: BarChart(BarChartData(
        maxY: 100, minY: 0, alignment: BarChartAlignment.spaceAround,
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 32, interval: 25)),
          bottomTitles: AxisTitles(sideTitles: SideTitles(
            showTitles: true, reservedSize: 24,
            getTitlesWidget: (v, m) {
              final i = v.toInt();
              if (i < 0 || i >= items.length) return const SizedBox();
              return Padding(padding: const EdgeInsets.only(top: 6), child: Text('${items[i][labelKey]}', style: const TextStyle(fontSize: 10)));
            },
          )),
        ),
        barGroups: [
          for (var i = 0; i < items.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(toY: (items[i]['percentage'] as num).toDouble(), color: kOrange, width: 18, borderRadius: BorderRadius.circular(6)),
            ]),
        ],
      )),
    );
  }
}

/// Subject row with progress bar (student dashboards).
class SubjectProgress extends StatelessWidget {
  final Map s;
  const SubjectProgress(this.s, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = (s['percentage'] as num).toDouble();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(child: Text('${s['name']}  (${s['code']})', style: const TextStyle(fontWeight: FontWeight.w500))),
          Text('${s['attended']}/${s['lectures']} · ${p.toStringAsFixed(p % 1 == 0 ? 0 : 1)}%', style: const TextStyle(fontSize: 12, color: kGrey)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: p / 100, minHeight: 8, color: pctColor(p), backgroundColor: const Color(0xFFF3F4F6)),
        ),
      ]),
    );
  }
}

Color categoryColor(String c) => {'Exam': kRed, 'Holiday': kGreen, 'Event': const Color(0xFF3B82F6)}[c] ?? kOrange;

Widget noticeCard(Map n, {Widget? trailing}) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${n['title']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: categoryColor('${n['category']}').withAlpha(30), borderRadius: BorderRadius.circular(20)),
              child: Text('${n['category']}', style: TextStyle(color: categoryColor('${n['category']}'), fontSize: 11, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 8),
          Text('${n['content'] ?? ''}', style: const TextStyle(color: kGrey, height: 1.4)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Text('${fmtDate(n['created_at'])}  ·  ${n['posted_by'] ?? ''}', style: const TextStyle(fontSize: 11, color: kGrey))),
            if (trailing != null) trailing,
          ]),
        ]),
      ),
    );
