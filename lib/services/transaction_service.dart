import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:wallet/core/boxes.dart';
import 'package:wallet/data/models/category.dart';
import 'package:wallet/data/models/source.dart';
import 'package:wallet/data/models/transaction.dart';
import 'package:wallet/data/models/transaction_type.dart';

/// Everything the UI collects, before it becomes a saved [Transaction].
class TransactionInput {
  final double amount;
  final DateTime date;
  final String note;
  final TransactionType type;
  final Category? category;
  final Source? source;
  final Source? destination;

  /// Only used by [TransactionService.add] (SMS import). Edits keep the
  /// hash of the transaction being edited.
  final String? smsHash;

  const TransactionInput({
    required this.amount,
    required this.date,
    required this.note,
    required this.type,
    this.category,
    this.source,
    this.destination,
    this.smsHash,
  });
}

class TransactionResult {
  final bool success;
  final String? error;
  final Transaction? transaction;

  const TransactionResult.ok([this.transaction])
      : success = true,
        error = null;

  const TransactionResult.fail(this.error)
      : success = false,
        transaction = null;
}

/// The ONLY place allowed to change source balances.
///
/// Every operation: validate everything first, mutate second.
/// Nothing is changed if validation fails.
class TransactionService {
  TransactionService._();

  static const _uuid = Uuid();

  static double round2(double v) => (v * 100).roundToDouble() / 100;

  // ---------------------------------------------------------------- public

  static Future<TransactionResult> add(
    TransactionInput input, {
    String? id,
  }) async {
    final error = _validate(input);
    if (error != null) return TransactionResult.fail(error);

    final txBox = Boxes.getTransactions();
    final txId = id ?? _uuid.v4();

    // Guards against double-tap / re-saving the same SMS draft.
    if (txBox.containsKey(txId)) {
      return const TransactionResult.fail('This transaction is already saved');
    }
    final hash = input.smsHash;
    if (hash != null && txBox.values.any((t) => t.smsHash == hash)) {
      return const TransactionResult.fail('This SMS is already imported');
    }

    final tx = _build(txId, input, hash);
    await _applyDeltas(_effect(tx));
    await txBox.put(tx.id, tx);
    return TransactionResult.ok(tx);
  }

  static Future<TransactionResult> update(
    Transaction old,
    TransactionInput input,
  ) async {
    final error = _validate(input);
    if (error != null) return TransactionResult.fail(error);

    final txBox = Boxes.getTransactions();
    if (!txBox.containsKey(old.id)) {
      return const TransactionResult.fail('Transaction not found');
    }

    // smsHash is preserved so an edited SMS transaction is never
    // offered again as a new suggestion.
    final tx = _build(old.id, input, old.smsHash);

    // net change = new effect - old effect
    final deltas = Map<String, double>.of(_effect(tx));
    _effect(old).forEach((k, v) => deltas[k] = (deltas[k] ?? 0) - v);

    await _applyDeltas(deltas);
    await txBox.put(tx.id, tx);
    return TransactionResult.ok(tx);
  }

  static Future<TransactionResult> delete(Transaction tx) async {
    final txBox = Boxes.getTransactions();
    if (!txBox.containsKey(tx.id)) {
      return const TransactionResult.fail('Transaction not found');
    }

    final deltas = <String, double>{};
    _effect(tx).forEach((k, v) => deltas[k] = -v);

    await _applyDeltas(deltas);
    await txBox.delete(tx.id);
    return const TransactionResult.ok();
  }

  // --------------------------------------------------------------- private

  static String? _validate(TransactionInput i) {
    if (!i.amount.isFinite || i.amount <= 0) return 'Enter a valid amount';

    final sources = Boxes.getSources();
    final src = i.source;

    if (i.type == TransactionType.transfer) {
      final dst = i.destination;
      if (src == null || dst == null) return 'Select both sources';
      if (src.id == dst.id) return 'Cannot transfer to same source';
      if (sources.get(src.id) == null || sources.get(dst.id) == null) {
        return 'Source not found';
      }
    } else {
      if (i.category == null || src == null) return 'Select category & source';
      if (sources.get(src.id) == null) return 'Source not found';
    }
    return null;
  }

  static Transaction _build(String id, TransactionInput i, String? smsHash) {
    final sources = Boxes.getSources();
    final isTransfer = i.type == TransactionType.transfer;

    return Transaction(
      id: id,
      amount: round2(i.amount),
      createdDate: i.date,
      note: i.note,
      category: isTransfer ? _transferCategory() : i.category!,
      source: sources.get(i.source!.id)!,
      destinationSource:
          isTransfer ? sources.get(i.destination!.id)! : null,
      type: i.type,
      smsHash: smsHash,
    );
  }

  static Category _transferCategory() => Category(
        id: 'transfer',
        name: 'Transfer',
        iconIndex: 0,
        colorValue: Colors.blue.toARGB32(),
        order: 0,
      );

  /// How a transaction changes balances: sourceId -> signed amount.
  static Map<String, double> _effect(Transaction tx) {
    final m = <String, double>{};
    final a = tx.amount;
    if (tx.type == TransactionType.income) {
      m[tx.source.id] = a;
    } else if (tx.type == TransactionType.transfer) {
      m[tx.source.id] = -a;
      final dest = tx.destinationSource;
      if (dest != null) m[dest.id] = (m[dest.id] ?? 0) + a;
    } else {
      m[tx.source.id] = -a;
    }
    return m;
  }

  /// Sources that no longer exist are skipped: their balance is gone anyway,
  /// and it must not block reverting/applying the other side.
  static Future<void> _applyDeltas(Map<String, double> deltas) async {
    final box = Boxes.getSources();
    final now = DateTime.now();
    for (final e in deltas.entries) {
      if (e.value.abs() < 0.005) continue;
      final s = box.get(e.key);
      if (s == null) continue;
      s.balance = round2(s.balance + e.value);
      s.lastUpdated = now;
      await s.save();
    }
  }
}
