// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $AreaVisitsTable extends AreaVisits
    with TableInfo<$AreaVisitsTable, AreaVisit> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AreaVisitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _areaIdMeta = const VerificationMeta('areaId');
  @override
  late final GeneratedColumn<String> areaId = GeneratedColumn<String>(
    'area_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _passedMeta = const VerificationMeta('passed');
  @override
  late final GeneratedColumn<bool> passed = GeneratedColumn<bool>(
    'passed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("passed" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _alightedMeta = const VerificationMeta(
    'alighted',
  );
  @override
  late final GeneratedColumn<bool> alighted = GeneratedColumn<bool>(
    'alighted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("alighted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _walkedMeta = const VerificationMeta('walked');
  @override
  late final GeneratedColumn<bool> walked = GeneratedColumn<bool>(
    'walked',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("walked" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _stayedMeta = const VerificationMeta('stayed');
  @override
  late final GeneratedColumn<bool> stayed = GeneratedColumn<bool>(
    'stayed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("stayed" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _livedMeta = const VerificationMeta('lived');
  @override
  late final GeneratedColumn<bool> lived = GeneratedColumn<bool>(
    'lived',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("lived" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _memoMeta = const VerificationMeta('memo');
  @override
  late final GeneratedColumn<String> memo = GeneratedColumn<String>(
    'memo',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _visitedOnMeta = const VerificationMeta(
    'visitedOn',
  );
  @override
  late final GeneratedColumn<DateTime> visitedOn = GeneratedColumn<DateTime>(
    'visited_on',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    areaId,
    passed,
    alighted,
    walked,
    stayed,
    lived,
    memo,
    visitedOn,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'area_visits';
  @override
  VerificationContext validateIntegrity(
    Insertable<AreaVisit> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('area_id')) {
      context.handle(
        _areaIdMeta,
        areaId.isAcceptableOrUnknown(data['area_id']!, _areaIdMeta),
      );
    } else if (isInserting) {
      context.missing(_areaIdMeta);
    }
    if (data.containsKey('passed')) {
      context.handle(
        _passedMeta,
        passed.isAcceptableOrUnknown(data['passed']!, _passedMeta),
      );
    }
    if (data.containsKey('alighted')) {
      context.handle(
        _alightedMeta,
        alighted.isAcceptableOrUnknown(data['alighted']!, _alightedMeta),
      );
    }
    if (data.containsKey('walked')) {
      context.handle(
        _walkedMeta,
        walked.isAcceptableOrUnknown(data['walked']!, _walkedMeta),
      );
    }
    if (data.containsKey('stayed')) {
      context.handle(
        _stayedMeta,
        stayed.isAcceptableOrUnknown(data['stayed']!, _stayedMeta),
      );
    }
    if (data.containsKey('lived')) {
      context.handle(
        _livedMeta,
        lived.isAcceptableOrUnknown(data['lived']!, _livedMeta),
      );
    }
    if (data.containsKey('memo')) {
      context.handle(
        _memoMeta,
        memo.isAcceptableOrUnknown(data['memo']!, _memoMeta),
      );
    }
    if (data.containsKey('visited_on')) {
      context.handle(
        _visitedOnMeta,
        visitedOn.isAcceptableOrUnknown(data['visited_on']!, _visitedOnMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {areaId};
  @override
  AreaVisit map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AreaVisit(
      areaId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}area_id'],
      )!,
      passed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}passed'],
      )!,
      alighted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}alighted'],
      )!,
      walked: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}walked'],
      )!,
      stayed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}stayed'],
      )!,
      lived: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}lived'],
      )!,
      memo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}memo'],
      )!,
      visitedOn: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}visited_on'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $AreaVisitsTable createAlias(String alias) {
    return $AreaVisitsTable(attachedDatabase, alias);
  }
}

class AreaVisit extends DataClass implements Insertable<AreaVisit> {
  final String areaId;
  final bool passed;
  final bool alighted;
  final bool walked;
  final bool stayed;
  final bool lived;
  final String memo;

  /// 訪問日（日付だけ）。地図で付けた記録の日付で、分からなければ null（版3で追加）
  final DateTime? visitedOn;
  final DateTime updatedAt;
  const AreaVisit({
    required this.areaId,
    required this.passed,
    required this.alighted,
    required this.walked,
    required this.stayed,
    required this.lived,
    required this.memo,
    this.visitedOn,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['area_id'] = Variable<String>(areaId);
    map['passed'] = Variable<bool>(passed);
    map['alighted'] = Variable<bool>(alighted);
    map['walked'] = Variable<bool>(walked);
    map['stayed'] = Variable<bool>(stayed);
    map['lived'] = Variable<bool>(lived);
    map['memo'] = Variable<String>(memo);
    if (!nullToAbsent || visitedOn != null) {
      map['visited_on'] = Variable<DateTime>(visitedOn);
    }
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  AreaVisitsCompanion toCompanion(bool nullToAbsent) {
    return AreaVisitsCompanion(
      areaId: Value(areaId),
      passed: Value(passed),
      alighted: Value(alighted),
      walked: Value(walked),
      stayed: Value(stayed),
      lived: Value(lived),
      memo: Value(memo),
      visitedOn: visitedOn == null && nullToAbsent
          ? const Value.absent()
          : Value(visitedOn),
      updatedAt: Value(updatedAt),
    );
  }

  factory AreaVisit.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AreaVisit(
      areaId: serializer.fromJson<String>(json['areaId']),
      passed: serializer.fromJson<bool>(json['passed']),
      alighted: serializer.fromJson<bool>(json['alighted']),
      walked: serializer.fromJson<bool>(json['walked']),
      stayed: serializer.fromJson<bool>(json['stayed']),
      lived: serializer.fromJson<bool>(json['lived']),
      memo: serializer.fromJson<String>(json['memo']),
      visitedOn: serializer.fromJson<DateTime?>(json['visitedOn']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'areaId': serializer.toJson<String>(areaId),
      'passed': serializer.toJson<bool>(passed),
      'alighted': serializer.toJson<bool>(alighted),
      'walked': serializer.toJson<bool>(walked),
      'stayed': serializer.toJson<bool>(stayed),
      'lived': serializer.toJson<bool>(lived),
      'memo': serializer.toJson<String>(memo),
      'visitedOn': serializer.toJson<DateTime?>(visitedOn),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  AreaVisit copyWith({
    String? areaId,
    bool? passed,
    bool? alighted,
    bool? walked,
    bool? stayed,
    bool? lived,
    String? memo,
    Value<DateTime?> visitedOn = const Value.absent(),
    DateTime? updatedAt,
  }) => AreaVisit(
    areaId: areaId ?? this.areaId,
    passed: passed ?? this.passed,
    alighted: alighted ?? this.alighted,
    walked: walked ?? this.walked,
    stayed: stayed ?? this.stayed,
    lived: lived ?? this.lived,
    memo: memo ?? this.memo,
    visitedOn: visitedOn.present ? visitedOn.value : this.visitedOn,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AreaVisit copyWithCompanion(AreaVisitsCompanion data) {
    return AreaVisit(
      areaId: data.areaId.present ? data.areaId.value : this.areaId,
      passed: data.passed.present ? data.passed.value : this.passed,
      alighted: data.alighted.present ? data.alighted.value : this.alighted,
      walked: data.walked.present ? data.walked.value : this.walked,
      stayed: data.stayed.present ? data.stayed.value : this.stayed,
      lived: data.lived.present ? data.lived.value : this.lived,
      memo: data.memo.present ? data.memo.value : this.memo,
      visitedOn: data.visitedOn.present ? data.visitedOn.value : this.visitedOn,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AreaVisit(')
          ..write('areaId: $areaId, ')
          ..write('passed: $passed, ')
          ..write('alighted: $alighted, ')
          ..write('walked: $walked, ')
          ..write('stayed: $stayed, ')
          ..write('lived: $lived, ')
          ..write('memo: $memo, ')
          ..write('visitedOn: $visitedOn, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    areaId,
    passed,
    alighted,
    walked,
    stayed,
    lived,
    memo,
    visitedOn,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AreaVisit &&
          other.areaId == this.areaId &&
          other.passed == this.passed &&
          other.alighted == this.alighted &&
          other.walked == this.walked &&
          other.stayed == this.stayed &&
          other.lived == this.lived &&
          other.memo == this.memo &&
          other.visitedOn == this.visitedOn &&
          other.updatedAt == this.updatedAt);
}

class AreaVisitsCompanion extends UpdateCompanion<AreaVisit> {
  final Value<String> areaId;
  final Value<bool> passed;
  final Value<bool> alighted;
  final Value<bool> walked;
  final Value<bool> stayed;
  final Value<bool> lived;
  final Value<String> memo;
  final Value<DateTime?> visitedOn;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const AreaVisitsCompanion({
    this.areaId = const Value.absent(),
    this.passed = const Value.absent(),
    this.alighted = const Value.absent(),
    this.walked = const Value.absent(),
    this.stayed = const Value.absent(),
    this.lived = const Value.absent(),
    this.memo = const Value.absent(),
    this.visitedOn = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AreaVisitsCompanion.insert({
    required String areaId,
    this.passed = const Value.absent(),
    this.alighted = const Value.absent(),
    this.walked = const Value.absent(),
    this.stayed = const Value.absent(),
    this.lived = const Value.absent(),
    this.memo = const Value.absent(),
    this.visitedOn = const Value.absent(),
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : areaId = Value(areaId),
       updatedAt = Value(updatedAt);
  static Insertable<AreaVisit> custom({
    Expression<String>? areaId,
    Expression<bool>? passed,
    Expression<bool>? alighted,
    Expression<bool>? walked,
    Expression<bool>? stayed,
    Expression<bool>? lived,
    Expression<String>? memo,
    Expression<DateTime>? visitedOn,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (areaId != null) 'area_id': areaId,
      if (passed != null) 'passed': passed,
      if (alighted != null) 'alighted': alighted,
      if (walked != null) 'walked': walked,
      if (stayed != null) 'stayed': stayed,
      if (lived != null) 'lived': lived,
      if (memo != null) 'memo': memo,
      if (visitedOn != null) 'visited_on': visitedOn,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AreaVisitsCompanion copyWith({
    Value<String>? areaId,
    Value<bool>? passed,
    Value<bool>? alighted,
    Value<bool>? walked,
    Value<bool>? stayed,
    Value<bool>? lived,
    Value<String>? memo,
    Value<DateTime?>? visitedOn,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return AreaVisitsCompanion(
      areaId: areaId ?? this.areaId,
      passed: passed ?? this.passed,
      alighted: alighted ?? this.alighted,
      walked: walked ?? this.walked,
      stayed: stayed ?? this.stayed,
      lived: lived ?? this.lived,
      memo: memo ?? this.memo,
      visitedOn: visitedOn ?? this.visitedOn,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (areaId.present) {
      map['area_id'] = Variable<String>(areaId.value);
    }
    if (passed.present) {
      map['passed'] = Variable<bool>(passed.value);
    }
    if (alighted.present) {
      map['alighted'] = Variable<bool>(alighted.value);
    }
    if (walked.present) {
      map['walked'] = Variable<bool>(walked.value);
    }
    if (stayed.present) {
      map['stayed'] = Variable<bool>(stayed.value);
    }
    if (lived.present) {
      map['lived'] = Variable<bool>(lived.value);
    }
    if (memo.present) {
      map['memo'] = Variable<String>(memo.value);
    }
    if (visitedOn.present) {
      map['visited_on'] = Variable<DateTime>(visitedOn.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AreaVisitsCompanion(')
          ..write('areaId: $areaId, ')
          ..write('passed: $passed, ')
          ..write('alighted: $alighted, ')
          ..write('walked: $walked, ')
          ..write('stayed: $stayed, ')
          ..write('lived: $lived, ')
          ..write('memo: $memo, ')
          ..write('visitedOn: $visitedOn, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SegmentRidesTable extends SegmentRides
    with TableInfo<$SegmentRidesTable, SegmentRide> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SegmentRidesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _segIdMeta = const VerificationMeta('segId');
  @override
  late final GeneratedColumn<String> segId = GeneratedColumn<String>(
    'seg_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _riddenOnMeta = const VerificationMeta(
    'riddenOn',
  );
  @override
  late final GeneratedColumn<DateTime> riddenOn = GeneratedColumn<DateTime>(
    'ridden_on',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [segId, riddenOn, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'segment_rides';
  @override
  VerificationContext validateIntegrity(
    Insertable<SegmentRide> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('seg_id')) {
      context.handle(
        _segIdMeta,
        segId.isAcceptableOrUnknown(data['seg_id']!, _segIdMeta),
      );
    } else if (isInserting) {
      context.missing(_segIdMeta);
    }
    if (data.containsKey('ridden_on')) {
      context.handle(
        _riddenOnMeta,
        riddenOn.isAcceptableOrUnknown(data['ridden_on']!, _riddenOnMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {segId};
  @override
  SegmentRide map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SegmentRide(
      segId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}seg_id'],
      )!,
      riddenOn: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}ridden_on'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $SegmentRidesTable createAlias(String alias) {
    return $SegmentRidesTable(attachedDatabase, alias);
  }
}

class SegmentRide extends DataClass implements Insertable<SegmentRide> {
  final String segId;

  /// 乗車日（分からなければ null）。R2 で入力できるようにする
  final DateTime? riddenOn;
  final DateTime updatedAt;
  const SegmentRide({
    required this.segId,
    this.riddenOn,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['seg_id'] = Variable<String>(segId);
    if (!nullToAbsent || riddenOn != null) {
      map['ridden_on'] = Variable<DateTime>(riddenOn);
    }
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  SegmentRidesCompanion toCompanion(bool nullToAbsent) {
    return SegmentRidesCompanion(
      segId: Value(segId),
      riddenOn: riddenOn == null && nullToAbsent
          ? const Value.absent()
          : Value(riddenOn),
      updatedAt: Value(updatedAt),
    );
  }

  factory SegmentRide.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SegmentRide(
      segId: serializer.fromJson<String>(json['segId']),
      riddenOn: serializer.fromJson<DateTime?>(json['riddenOn']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'segId': serializer.toJson<String>(segId),
      'riddenOn': serializer.toJson<DateTime?>(riddenOn),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  SegmentRide copyWith({
    String? segId,
    Value<DateTime?> riddenOn = const Value.absent(),
    DateTime? updatedAt,
  }) => SegmentRide(
    segId: segId ?? this.segId,
    riddenOn: riddenOn.present ? riddenOn.value : this.riddenOn,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  SegmentRide copyWithCompanion(SegmentRidesCompanion data) {
    return SegmentRide(
      segId: data.segId.present ? data.segId.value : this.segId,
      riddenOn: data.riddenOn.present ? data.riddenOn.value : this.riddenOn,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SegmentRide(')
          ..write('segId: $segId, ')
          ..write('riddenOn: $riddenOn, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(segId, riddenOn, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SegmentRide &&
          other.segId == this.segId &&
          other.riddenOn == this.riddenOn &&
          other.updatedAt == this.updatedAt);
}

class SegmentRidesCompanion extends UpdateCompanion<SegmentRide> {
  final Value<String> segId;
  final Value<DateTime?> riddenOn;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const SegmentRidesCompanion({
    this.segId = const Value.absent(),
    this.riddenOn = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SegmentRidesCompanion.insert({
    required String segId,
    this.riddenOn = const Value.absent(),
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : segId = Value(segId),
       updatedAt = Value(updatedAt);
  static Insertable<SegmentRide> custom({
    Expression<String>? segId,
    Expression<DateTime>? riddenOn,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (segId != null) 'seg_id': segId,
      if (riddenOn != null) 'ridden_on': riddenOn,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SegmentRidesCompanion copyWith({
    Value<String>? segId,
    Value<DateTime?>? riddenOn,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return SegmentRidesCompanion(
      segId: segId ?? this.segId,
      riddenOn: riddenOn ?? this.riddenOn,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (segId.present) {
      map['seg_id'] = Variable<String>(segId.value);
    }
    if (riddenOn.present) {
      map['ridden_on'] = Variable<DateTime>(riddenOn.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SegmentRidesCompanion(')
          ..write('segId: $segId, ')
          ..write('riddenOn: $riddenOn, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AppMetaTable extends AppMeta with TableInfo<$AppMetaTable, AppMetaData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppMetaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppMetaData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  AppMetaData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppMetaData(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $AppMetaTable createAlias(String alias) {
    return $AppMetaTable(attachedDatabase, alias);
  }
}

class AppMetaData extends DataClass implements Insertable<AppMetaData> {
  final String key;
  final String value;
  const AppMetaData({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  AppMetaCompanion toCompanion(bool nullToAbsent) {
    return AppMetaCompanion(key: Value(key), value: Value(value));
  }

  factory AppMetaData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppMetaData(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  AppMetaData copyWith({String? key, String? value}) =>
      AppMetaData(key: key ?? this.key, value: value ?? this.value);
  AppMetaData copyWithCompanion(AppMetaCompanion data) {
    return AppMetaData(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppMetaData(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppMetaData &&
          other.key == this.key &&
          other.value == this.value);
}

class AppMetaCompanion extends UpdateCompanion<AppMetaData> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const AppMetaCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppMetaCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<AppMetaData> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppMetaCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return AppMetaCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppMetaCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $VisitRecordsTable extends VisitRecords
    with TableInfo<$VisitRecordsTable, VisitRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VisitRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _areaIdMeta = const VerificationMeta('areaId');
  @override
  late final GeneratedColumn<String> areaId = GeneratedColumn<String>(
    'area_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _visitedOnMeta = const VerificationMeta(
    'visitedOn',
  );
  @override
  late final GeneratedColumn<DateTime> visitedOn = GeneratedColumn<DateTime>(
    'visited_on',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _memoMeta = const VerificationMeta('memo');
  @override
  late final GeneratedColumn<String> memo = GeneratedColumn<String>(
    'memo',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _tripIdMeta = const VerificationMeta('tripId');
  @override
  late final GeneratedColumn<int> tripId = GeneratedColumn<int>(
    'trip_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    areaId,
    status,
    visitedOn,
    memo,
    tripId,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'visit_records';
  @override
  VerificationContext validateIntegrity(
    Insertable<VisitRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('area_id')) {
      context.handle(
        _areaIdMeta,
        areaId.isAcceptableOrUnknown(data['area_id']!, _areaIdMeta),
      );
    } else if (isInserting) {
      context.missing(_areaIdMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('visited_on')) {
      context.handle(
        _visitedOnMeta,
        visitedOn.isAcceptableOrUnknown(data['visited_on']!, _visitedOnMeta),
      );
    }
    if (data.containsKey('memo')) {
      context.handle(
        _memoMeta,
        memo.isAcceptableOrUnknown(data['memo']!, _memoMeta),
      );
    }
    if (data.containsKey('trip_id')) {
      context.handle(
        _tripIdMeta,
        tripId.isAcceptableOrUnknown(data['trip_id']!, _tripIdMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  VisitRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VisitRecord(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      areaId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}area_id'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      visitedOn: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}visited_on'],
      ),
      memo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}memo'],
      )!,
      tripId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}trip_id'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $VisitRecordsTable createAlias(String alias) {
    return $VisitRecordsTable(attachedDatabase, alias);
  }
}

class VisitRecord extends DataClass implements Insertable<VisitRecord> {
  final int id;
  final String areaId;

  /// 段階（VisitStatus.key）
  final String status;

  /// 訪問日（日付だけ）。覚えていなければ null
  final DateTime? visitedOn;
  final String memo;

  /// 旅行（旅行記を作るときに使う。今は常に null）
  final int? tripId;
  final DateTime updatedAt;
  const VisitRecord({
    required this.id,
    required this.areaId,
    required this.status,
    this.visitedOn,
    required this.memo,
    this.tripId,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['area_id'] = Variable<String>(areaId);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || visitedOn != null) {
      map['visited_on'] = Variable<DateTime>(visitedOn);
    }
    map['memo'] = Variable<String>(memo);
    if (!nullToAbsent || tripId != null) {
      map['trip_id'] = Variable<int>(tripId);
    }
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  VisitRecordsCompanion toCompanion(bool nullToAbsent) {
    return VisitRecordsCompanion(
      id: Value(id),
      areaId: Value(areaId),
      status: Value(status),
      visitedOn: visitedOn == null && nullToAbsent
          ? const Value.absent()
          : Value(visitedOn),
      memo: Value(memo),
      tripId: tripId == null && nullToAbsent
          ? const Value.absent()
          : Value(tripId),
      updatedAt: Value(updatedAt),
    );
  }

  factory VisitRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VisitRecord(
      id: serializer.fromJson<int>(json['id']),
      areaId: serializer.fromJson<String>(json['areaId']),
      status: serializer.fromJson<String>(json['status']),
      visitedOn: serializer.fromJson<DateTime?>(json['visitedOn']),
      memo: serializer.fromJson<String>(json['memo']),
      tripId: serializer.fromJson<int?>(json['tripId']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'areaId': serializer.toJson<String>(areaId),
      'status': serializer.toJson<String>(status),
      'visitedOn': serializer.toJson<DateTime?>(visitedOn),
      'memo': serializer.toJson<String>(memo),
      'tripId': serializer.toJson<int?>(tripId),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  VisitRecord copyWith({
    int? id,
    String? areaId,
    String? status,
    Value<DateTime?> visitedOn = const Value.absent(),
    String? memo,
    Value<int?> tripId = const Value.absent(),
    DateTime? updatedAt,
  }) => VisitRecord(
    id: id ?? this.id,
    areaId: areaId ?? this.areaId,
    status: status ?? this.status,
    visitedOn: visitedOn.present ? visitedOn.value : this.visitedOn,
    memo: memo ?? this.memo,
    tripId: tripId.present ? tripId.value : this.tripId,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  VisitRecord copyWithCompanion(VisitRecordsCompanion data) {
    return VisitRecord(
      id: data.id.present ? data.id.value : this.id,
      areaId: data.areaId.present ? data.areaId.value : this.areaId,
      status: data.status.present ? data.status.value : this.status,
      visitedOn: data.visitedOn.present ? data.visitedOn.value : this.visitedOn,
      memo: data.memo.present ? data.memo.value : this.memo,
      tripId: data.tripId.present ? data.tripId.value : this.tripId,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VisitRecord(')
          ..write('id: $id, ')
          ..write('areaId: $areaId, ')
          ..write('status: $status, ')
          ..write('visitedOn: $visitedOn, ')
          ..write('memo: $memo, ')
          ..write('tripId: $tripId, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, areaId, status, visitedOn, memo, tripId, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VisitRecord &&
          other.id == this.id &&
          other.areaId == this.areaId &&
          other.status == this.status &&
          other.visitedOn == this.visitedOn &&
          other.memo == this.memo &&
          other.tripId == this.tripId &&
          other.updatedAt == this.updatedAt);
}

class VisitRecordsCompanion extends UpdateCompanion<VisitRecord> {
  final Value<int> id;
  final Value<String> areaId;
  final Value<String> status;
  final Value<DateTime?> visitedOn;
  final Value<String> memo;
  final Value<int?> tripId;
  final Value<DateTime> updatedAt;
  const VisitRecordsCompanion({
    this.id = const Value.absent(),
    this.areaId = const Value.absent(),
    this.status = const Value.absent(),
    this.visitedOn = const Value.absent(),
    this.memo = const Value.absent(),
    this.tripId = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  VisitRecordsCompanion.insert({
    this.id = const Value.absent(),
    required String areaId,
    required String status,
    this.visitedOn = const Value.absent(),
    this.memo = const Value.absent(),
    this.tripId = const Value.absent(),
    required DateTime updatedAt,
  }) : areaId = Value(areaId),
       status = Value(status),
       updatedAt = Value(updatedAt);
  static Insertable<VisitRecord> custom({
    Expression<int>? id,
    Expression<String>? areaId,
    Expression<String>? status,
    Expression<DateTime>? visitedOn,
    Expression<String>? memo,
    Expression<int>? tripId,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (areaId != null) 'area_id': areaId,
      if (status != null) 'status': status,
      if (visitedOn != null) 'visited_on': visitedOn,
      if (memo != null) 'memo': memo,
      if (tripId != null) 'trip_id': tripId,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  VisitRecordsCompanion copyWith({
    Value<int>? id,
    Value<String>? areaId,
    Value<String>? status,
    Value<DateTime?>? visitedOn,
    Value<String>? memo,
    Value<int?>? tripId,
    Value<DateTime>? updatedAt,
  }) {
    return VisitRecordsCompanion(
      id: id ?? this.id,
      areaId: areaId ?? this.areaId,
      status: status ?? this.status,
      visitedOn: visitedOn ?? this.visitedOn,
      memo: memo ?? this.memo,
      tripId: tripId ?? this.tripId,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (areaId.present) {
      map['area_id'] = Variable<String>(areaId.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (visitedOn.present) {
      map['visited_on'] = Variable<DateTime>(visitedOn.value);
    }
    if (memo.present) {
      map['memo'] = Variable<String>(memo.value);
    }
    if (tripId.present) {
      map['trip_id'] = Variable<int>(tripId.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VisitRecordsCompanion(')
          ..write('id: $id, ')
          ..write('areaId: $areaId, ')
          ..write('status: $status, ')
          ..write('visitedOn: $visitedOn, ')
          ..write('memo: $memo, ')
          ..write('tripId: $tripId, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $AreaVisitsTable areaVisits = $AreaVisitsTable(this);
  late final $SegmentRidesTable segmentRides = $SegmentRidesTable(this);
  late final $AppMetaTable appMeta = $AppMetaTable(this);
  late final $VisitRecordsTable visitRecords = $VisitRecordsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    areaVisits,
    segmentRides,
    appMeta,
    visitRecords,
  ];
}

typedef $$AreaVisitsTableCreateCompanionBuilder = AreaVisitsCompanion Function({
  required String areaId,
  Value<bool> passed,
  Value<bool> alighted,
  Value<bool> walked,
  Value<bool> stayed,
  Value<bool> lived,
  Value<String> memo,
  Value<DateTime?> visitedOn,
  required DateTime updatedAt,
  Value<int> rowid,
});
typedef $$AreaVisitsTableUpdateCompanionBuilder = AreaVisitsCompanion Function({
  Value<String> areaId,
  Value<bool> passed,
  Value<bool> alighted,
  Value<bool> walked,
  Value<bool> stayed,
  Value<bool> lived,
  Value<String> memo,
  Value<DateTime?> visitedOn,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});

class $$AreaVisitsTableFilterComposer
    extends Composer<_$AppDatabase, $AreaVisitsTable> {
  $$AreaVisitsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get areaId => $composableBuilder(
    column: $table.areaId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get passed => $composableBuilder(
    column: $table.passed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get alighted => $composableBuilder(
    column: $table.alighted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get walked => $composableBuilder(
    column: $table.walked,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get stayed => $composableBuilder(
    column: $table.stayed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get lived => $composableBuilder(
    column: $table.lived,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get visitedOn => $composableBuilder(
    column: $table.visitedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AreaVisitsTableOrderingComposer
    extends Composer<_$AppDatabase, $AreaVisitsTable> {
  $$AreaVisitsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get areaId => $composableBuilder(
    column: $table.areaId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get passed => $composableBuilder(
    column: $table.passed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get alighted => $composableBuilder(
    column: $table.alighted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get walked => $composableBuilder(
    column: $table.walked,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get stayed => $composableBuilder(
    column: $table.stayed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get lived => $composableBuilder(
    column: $table.lived,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get visitedOn => $composableBuilder(
    column: $table.visitedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AreaVisitsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AreaVisitsTable> {
  $$AreaVisitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get areaId =>
      $composableBuilder(column: $table.areaId, builder: (column) => column);

  GeneratedColumn<bool> get passed =>
      $composableBuilder(column: $table.passed, builder: (column) => column);

  GeneratedColumn<bool> get alighted =>
      $composableBuilder(column: $table.alighted, builder: (column) => column);

  GeneratedColumn<bool> get walked =>
      $composableBuilder(column: $table.walked, builder: (column) => column);

  GeneratedColumn<bool> get stayed =>
      $composableBuilder(column: $table.stayed, builder: (column) => column);

  GeneratedColumn<bool> get lived =>
      $composableBuilder(column: $table.lived, builder: (column) => column);

  GeneratedColumn<String> get memo =>
      $composableBuilder(column: $table.memo, builder: (column) => column);

  GeneratedColumn<DateTime> get visitedOn =>
      $composableBuilder(column: $table.visitedOn, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$AreaVisitsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AreaVisitsTable,
          AreaVisit,
          $$AreaVisitsTableFilterComposer,
          $$AreaVisitsTableOrderingComposer,
          $$AreaVisitsTableAnnotationComposer,
          $$AreaVisitsTableCreateCompanionBuilder,
          $$AreaVisitsTableUpdateCompanionBuilder,
          (
            AreaVisit,
            BaseReferences<_$AppDatabase, $AreaVisitsTable, AreaVisit>,
          ),
          AreaVisit,
          PrefetchHooks Function()
        > {
  $$AreaVisitsTableTableManager(_$AppDatabase db, $AreaVisitsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AreaVisitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AreaVisitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AreaVisitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> areaId = const Value.absent(),
                Value<bool> passed = const Value.absent(),
                Value<bool> alighted = const Value.absent(),
                Value<bool> walked = const Value.absent(),
                Value<bool> stayed = const Value.absent(),
                Value<bool> lived = const Value.absent(),
                Value<String> memo = const Value.absent(),
                Value<DateTime?> visitedOn = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AreaVisitsCompanion(
                areaId: areaId,
                passed: passed,
                alighted: alighted,
                walked: walked,
                stayed: stayed,
                lived: lived,
                memo: memo,
                visitedOn: visitedOn,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String areaId,
                Value<bool> passed = const Value.absent(),
                Value<bool> alighted = const Value.absent(),
                Value<bool> walked = const Value.absent(),
                Value<bool> stayed = const Value.absent(),
                Value<bool> lived = const Value.absent(),
                Value<String> memo = const Value.absent(),
                Value<DateTime?> visitedOn = const Value.absent(),
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => AreaVisitsCompanion.insert(
                areaId: areaId,
                passed: passed,
                alighted: alighted,
                walked: walked,
                stayed: stayed,
                lived: lived,
                memo: memo,
                visitedOn: visitedOn,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AreaVisitsTable, AreaVisit>(table),
                  BaseReferences<_$AppDatabase, $AreaVisitsTable, AreaVisit>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AreaVisitsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AreaVisitsTable,
      AreaVisit,
      $$AreaVisitsTableFilterComposer,
      $$AreaVisitsTableOrderingComposer,
      $$AreaVisitsTableAnnotationComposer,
      $$AreaVisitsTableCreateCompanionBuilder,
      $$AreaVisitsTableUpdateCompanionBuilder,
      (AreaVisit, BaseReferences<_$AppDatabase, $AreaVisitsTable, AreaVisit>),
      AreaVisit,
      PrefetchHooks Function()
    >;
typedef $$SegmentRidesTableCreateCompanionBuilder =
    SegmentRidesCompanion Function({
      required String segId,
      Value<DateTime?> riddenOn,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$SegmentRidesTableUpdateCompanionBuilder =
    SegmentRidesCompanion Function({
      Value<String> segId,
      Value<DateTime?> riddenOn,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$SegmentRidesTableFilterComposer
    extends Composer<_$AppDatabase, $SegmentRidesTable> {
  $$SegmentRidesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get segId => $composableBuilder(
    column: $table.segId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get riddenOn => $composableBuilder(
    column: $table.riddenOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SegmentRidesTableOrderingComposer
    extends Composer<_$AppDatabase, $SegmentRidesTable> {
  $$SegmentRidesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get segId => $composableBuilder(
    column: $table.segId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get riddenOn => $composableBuilder(
    column: $table.riddenOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SegmentRidesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SegmentRidesTable> {
  $$SegmentRidesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get segId =>
      $composableBuilder(column: $table.segId, builder: (column) => column);

  GeneratedColumn<DateTime> get riddenOn =>
      $composableBuilder(column: $table.riddenOn, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$SegmentRidesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SegmentRidesTable,
          SegmentRide,
          $$SegmentRidesTableFilterComposer,
          $$SegmentRidesTableOrderingComposer,
          $$SegmentRidesTableAnnotationComposer,
          $$SegmentRidesTableCreateCompanionBuilder,
          $$SegmentRidesTableUpdateCompanionBuilder,
          (
            SegmentRide,
            BaseReferences<_$AppDatabase, $SegmentRidesTable, SegmentRide>,
          ),
          SegmentRide,
          PrefetchHooks Function()
        > {
  $$SegmentRidesTableTableManager(_$AppDatabase db, $SegmentRidesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SegmentRidesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SegmentRidesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SegmentRidesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> segId = const Value.absent(),
                Value<DateTime?> riddenOn = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SegmentRidesCompanion(
                segId: segId,
                riddenOn: riddenOn,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String segId,
                Value<DateTime?> riddenOn = const Value.absent(),
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => SegmentRidesCompanion.insert(
                segId: segId,
                riddenOn: riddenOn,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SegmentRidesTable, SegmentRide>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SegmentRidesTable,
                    SegmentRide
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SegmentRidesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SegmentRidesTable,
      SegmentRide,
      $$SegmentRidesTableFilterComposer,
      $$SegmentRidesTableOrderingComposer,
      $$SegmentRidesTableAnnotationComposer,
      $$SegmentRidesTableCreateCompanionBuilder,
      $$SegmentRidesTableUpdateCompanionBuilder,
      (
        SegmentRide,
        BaseReferences<_$AppDatabase, $SegmentRidesTable, SegmentRide>,
      ),
      SegmentRide,
      PrefetchHooks Function()
    >;
typedef $$AppMetaTableCreateCompanionBuilder = AppMetaCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$AppMetaTableUpdateCompanionBuilder = AppMetaCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$AppMetaTableFilterComposer
    extends Composer<_$AppDatabase, $AppMetaTable> {
  $$AppMetaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AppMetaTableOrderingComposer
    extends Composer<_$AppDatabase, $AppMetaTable> {
  $$AppMetaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AppMetaTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppMetaTable> {
  $$AppMetaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$AppMetaTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppMetaTable,
          AppMetaData,
          $$AppMetaTableFilterComposer,
          $$AppMetaTableOrderingComposer,
          $$AppMetaTableAnnotationComposer,
          $$AppMetaTableCreateCompanionBuilder,
          $$AppMetaTableUpdateCompanionBuilder,
          (
            AppMetaData,
            BaseReferences<_$AppDatabase, $AppMetaTable, AppMetaData>,
          ),
          AppMetaData,
          PrefetchHooks Function()
        > {
  $$AppMetaTableTableManager(_$AppDatabase db, $AppMetaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppMetaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppMetaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppMetaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => AppMetaCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => AppMetaCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AppMetaTable, AppMetaData>(table),
                  BaseReferences<_$AppDatabase, $AppMetaTable, AppMetaData>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppMetaTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppMetaTable,
      AppMetaData,
      $$AppMetaTableFilterComposer,
      $$AppMetaTableOrderingComposer,
      $$AppMetaTableAnnotationComposer,
      $$AppMetaTableCreateCompanionBuilder,
      $$AppMetaTableUpdateCompanionBuilder,
      (AppMetaData, BaseReferences<_$AppDatabase, $AppMetaTable, AppMetaData>),
      AppMetaData,
      PrefetchHooks Function()
    >;
typedef $$VisitRecordsTableCreateCompanionBuilder =
    VisitRecordsCompanion Function({
      Value<int> id,
      required String areaId,
      required String status,
      Value<DateTime?> visitedOn,
      Value<String> memo,
      Value<int?> tripId,
      required DateTime updatedAt,
    });
typedef $$VisitRecordsTableUpdateCompanionBuilder =
    VisitRecordsCompanion Function({
      Value<int> id,
      Value<String> areaId,
      Value<String> status,
      Value<DateTime?> visitedOn,
      Value<String> memo,
      Value<int?> tripId,
      Value<DateTime> updatedAt,
    });

class $$VisitRecordsTableFilterComposer
    extends Composer<_$AppDatabase, $VisitRecordsTable> {
  $$VisitRecordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get areaId => $composableBuilder(
    column: $table.areaId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get visitedOn => $composableBuilder(
    column: $table.visitedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get tripId => $composableBuilder(
    column: $table.tripId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$VisitRecordsTableOrderingComposer
    extends Composer<_$AppDatabase, $VisitRecordsTable> {
  $$VisitRecordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get areaId => $composableBuilder(
    column: $table.areaId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get visitedOn => $composableBuilder(
    column: $table.visitedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get tripId => $composableBuilder(
    column: $table.tripId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$VisitRecordsTableAnnotationComposer
    extends Composer<_$AppDatabase, $VisitRecordsTable> {
  $$VisitRecordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get areaId =>
      $composableBuilder(column: $table.areaId, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<DateTime> get visitedOn =>
      $composableBuilder(column: $table.visitedOn, builder: (column) => column);

  GeneratedColumn<String> get memo =>
      $composableBuilder(column: $table.memo, builder: (column) => column);

  GeneratedColumn<int> get tripId =>
      $composableBuilder(column: $table.tripId, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$VisitRecordsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $VisitRecordsTable,
          VisitRecord,
          $$VisitRecordsTableFilterComposer,
          $$VisitRecordsTableOrderingComposer,
          $$VisitRecordsTableAnnotationComposer,
          $$VisitRecordsTableCreateCompanionBuilder,
          $$VisitRecordsTableUpdateCompanionBuilder,
          (
            VisitRecord,
            BaseReferences<_$AppDatabase, $VisitRecordsTable, VisitRecord>,
          ),
          VisitRecord,
          PrefetchHooks Function()
        > {
  $$VisitRecordsTableTableManager(_$AppDatabase db, $VisitRecordsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$VisitRecordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$VisitRecordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$VisitRecordsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> areaId = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime?> visitedOn = const Value.absent(),
                Value<String> memo = const Value.absent(),
                Value<int?> tripId = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => VisitRecordsCompanion(
                id: id,
                areaId: areaId,
                status: status,
                visitedOn: visitedOn,
                memo: memo,
                tripId: tripId,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String areaId,
                required String status,
                Value<DateTime?> visitedOn = const Value.absent(),
                Value<String> memo = const Value.absent(),
                Value<int?> tripId = const Value.absent(),
                required DateTime updatedAt,
              }) => VisitRecordsCompanion.insert(
                id: id,
                areaId: areaId,
                status: status,
                visitedOn: visitedOn,
                memo: memo,
                tripId: tripId,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$VisitRecordsTable, VisitRecord>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $VisitRecordsTable,
                    VisitRecord
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$VisitRecordsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $VisitRecordsTable,
      VisitRecord,
      $$VisitRecordsTableFilterComposer,
      $$VisitRecordsTableOrderingComposer,
      $$VisitRecordsTableAnnotationComposer,
      $$VisitRecordsTableCreateCompanionBuilder,
      $$VisitRecordsTableUpdateCompanionBuilder,
      (
        VisitRecord,
        BaseReferences<_$AppDatabase, $VisitRecordsTable, VisitRecord>,
      ),
      VisitRecord,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$AreaVisitsTableTableManager get areaVisits =>
      $$AreaVisitsTableTableManager(_db, _db.areaVisits);
  $$SegmentRidesTableTableManager get segmentRides =>
      $$SegmentRidesTableTableManager(_db, _db.segmentRides);
  $$AppMetaTableTableManager get appMeta =>
      $$AppMetaTableTableManager(_db, _db.appMeta);
  $$VisitRecordsTableTableManager get visitRecords =>
      $$VisitRecordsTableTableManager(_db, _db.visitRecords);
}
