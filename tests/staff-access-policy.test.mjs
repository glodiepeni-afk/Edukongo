import test from "node:test";
import assert from "node:assert/strict";
import {
  normalizeAssignments,
  canAccessClass,
  canAccessSubject,
  filterTeacherSnapshot,
  authorizeTeacherMutation
} from "../src/staff-access-policy.mjs";

const assignments = normalizeAssignments([
  { cls: "3e A", subjects: ["Mathématiques", "Physique"] },
  { cls: "4e B", subjects: ["Français"] }
]);
const snapshot = {
  students: [
    { id: "s1", name: "A", cls: "3e A" },
    { id: "s2", name: "B", cls: "3e A" },
    { id: "s3", name: "C", cls: "4e A" }
  ],
  grades: [
    { sid: "s1", subject: "Mathématiques", note: 12 },
    { sid: "s1", subject: "Français", note: 18 },
    { sid: "s3", subject: "Mathématiques", note: 10 }
  ],
  attendance: {
    "2026-12-01": { s1: true, s2: false, s3: true }
  },
  subjectAttendance: {
    "2026-12-01": { s1: false, s2: true, s3: true }
  },
  subjects: { "3e A": ["Mathématiques", "Physique", "Français"], "4e A": ["Mathématiques"] }
};

test("les listes de matières d'affectation mal formées sont refusées", () => {
  for (const subjects of [null, {}, "Mathématiques", 1]) {
    assert.throws(() => normalizeAssignments([
      { cls: "3e A", subjects }
    ]), TypeError);
  }
  assert.deepEqual(normalizeAssignments([
    { cls: "3e A" }
  ]).subjects.get("3e a"), new Set());
});

test("une classe attribuée n'ouvre pas automatiquement toutes ses matières", () => {
  assert.equal(canAccessClass(assignments, "3e A"), true);
  assert.equal(canAccessSubject(assignments, "3e A", "Mathématiques"), true);
  assert.equal(canAccessSubject(assignments, "3e A", "Français"), false);
});

test("la vue enseignant ne contient que les élèves, notes et présences autorisés", () => {
  const view = filterTeacherSnapshot(snapshot, assignments);
  assert.equal(view.partial, true);
  assert.deepEqual(view.students.map(s => s.id), ["s1", "s2"]);
  assert.deepEqual(view.grades.map(g => g.subject), ["Mathématiques"]);
  assert.deepEqual(view.attendance, { "2026-12-01": { s1: true, s2: false } });
  assert.deepEqual(view.subjectAttendance, {});
  assert.deepEqual(view.subjects["3e A"], ["Mathématiques", "Physique"]);
  assert.deepEqual(view.subjects["4e B"], []);
});

test("une note est autorisée seulement pour la classe et la matière affectées", () => {
  const student = { id: "s1", cls: "3e A" };
  assert.equal(authorizeTeacherMutation({
    operation: "grade.upsert",
    record: { sid: "s1", subject: "Mathématiques" },
    student, assignments
  }).allowed, true);
  assert.deepEqual(authorizeTeacherMutation({
    operation: "grade.upsert",
    record: { sid: "s1", subject: "Français" },
    student, assignments
  }), { allowed: false, reason: "subject_not_assigned" });
});

test("une présence générale exige une classe affectée", () => {
  assert.equal(authorizeTeacherMutation({
    operation: "attendance.upsert",
    record: { sid: "s1" },
    student: { id: "s1", cls: "3e A" },
    assignments
  }).allowed, true);
  assert.deepEqual(authorizeTeacherMutation({
    operation: "attendance.upsert",
    record: { sid: "s3" },
    student: { id: "s3", cls: "4e A" },
    assignments
  }), { allowed: false, reason: "class_not_assigned" });
});

test("un enregistrement visant un autre élève ou une autre classe est refusé", () => {
  const result = authorizeTeacherMutation({
    operation: "grade.upsert",
    record: { sid: "s2", cls: "4e A", subject: "Mathématiques" },
    student: { id: "s1", cls: "3e A" },
    assignments
  });
  assert.deepEqual(result, { allowed: false, reason: "student_mismatch" });
});

test("les remplacements de collections et opérations inconnues sont refusés", () => {
  assert.deepEqual(authorizeTeacherMutation({
    operation: "grades.replace",
    record: {},
    student: { id: "s1", cls: "3e A" },
    assignments
  }), { allowed: false, reason: "operation_not_allowed" });
});

test("les affectations mal formées sont rejetées", () => {
  assert.throws(() => normalizeAssignments([{ cls: "", subjects: [] }]), TypeError);
  assert.throws(() => normalizeAssignments([{ cls: "3e", subjects: [""] }]), TypeError);
});

test("les présences au format historique par date conservent uniquement les élèves autorisés", () => {
  const source = {
    ...snapshot,
    attendance: {
      "2026-12-01": { s1: true, s2: false, s3: true },
      "2026-12-02": { s3: true }
    }
  };
  const view = filterTeacherSnapshot(source, assignments);
  assert.deepEqual(view.attendance, {
    "2026-12-01": { s1: true, s2: false }
  });
});

test("une classe falsifiée sur une note ne contourne pas la classe réelle de l'élève", () => {
  const source = {
    ...snapshot,
    grades: [
      { sid: "s1", cls: "4e B", subject: "Français", note: 19 },
      { sid: "s1", cls: "3e A", subject: "Mathématiques", note: 12 }
    ]
  };
  const view = filterTeacherSnapshot(source, assignments);
  assert.deepEqual(view.grades.map(row => row.note), [12]);
});

test("une mutation ciblée avec une classe différente de celle de l'élève est refusée", () => {
  assert.deepEqual(authorizeTeacherMutation({
    operation: "grade.upsert",
    record: { sid: "s1", cls: "4e B", subject: "Français" },
    student: { id: "s1", cls: "3e A" },
    assignments
  }), { allowed: false, reason: "class_mismatch" });
});

test("une mutation sans identifiant stable d'élève est refusée si l'un des deux identifiants manque", () => {
  const cases = [
    { record: { sid: "", subject: "Mathématiques" }, student: { id: "s1", cls: "3e A" } },
    { record: { sid: "s1", subject: "Mathématiques" }, student: { id: "", cls: "3e A" } },
    { record: { sid: "   ", subject: "Mathématiques" }, student: { id: "s1", cls: "3e A" } }
  ];
  for (const operation of ["attendance.upsert", "grade.upsert"]) {
    for (const item of cases) {
      assert.deepEqual(authorizeTeacherMutation({
        operation,
        ...item,
        assignments
      }), { allowed: false, reason: "student_id_missing" });
    }
  }
});

test("une absence d'affectations ne provoque pas d'erreur ni d'accès implicite", () => {
  assert.deepEqual(authorizeTeacherMutation({
    operation: "attendance.upsert",
    record: { sid: "s1" },
    student: { id: "s1", cls: "3e A" }
  }), { allowed: false, reason: "assignments_unavailable" });
  assert.throws(() => filterTeacherSnapshot(snapshot, null), TypeError);
});

test("un instantané avec des identifiants d'élèves dupliqués est rejeté", () => {
  const ambiguous = {
    ...snapshot,
    students: [
      { id: "s1", name: "A", cls: "3e A" },
      { id: "s1", name: "Autre élève", cls: "4e B" }
    ]
  };
  assert.throws(() => filterTeacherSnapshot(ambiguous, assignments), TypeError);
});

test("une classe sans matière autorise la présence mais aucune note", () => {
  const limited = normalizeAssignments([{ cls: "5e C" }]);
  assert.equal(canAccessClass(limited, "5e C"), true);
  assert.equal(canAccessSubject(limited, "5e C", "Mathématiques"), false);
  assert.deepEqual(authorizeTeacherMutation({
    operation: "attendance.upsert",
    record: { sid: "s5" },
    student: { id: "s5", cls: "5e C" },
    assignments: limited
  }), { allowed: true, reason: null });
  assert.deepEqual(authorizeTeacherMutation({
    operation: "grade.upsert",
    record: { sid: "s5", subject: "Mathématiques" },
    student: { id: "s5", cls: "5e C" },
    assignments: limited
  }), { allowed: false, reason: "subject_not_assigned" });
});

test("des affectations répétées d'une même classe cumulent uniquement les matières explicitement données", () => {
  const combined = normalizeAssignments([
    { cls: "3e A", subjects: ["Mathématiques"] },
    { cls: "3e A", subjects: ["Physique"] }
  ]);
  assert.equal(canAccessSubject(combined, "3e A", "Mathématiques"), true);
  assert.equal(canAccessSubject(combined, "3e A", "Physique"), true);
  assert.equal(canAccessSubject(combined, "3e A", "Français"), false);
});


test("un élève sans identifiant stable est exclu de la vue enseignant", () => {
  const source = {
    ...snapshot,
    students: [
      { id: "s1", name: "A", cls: "3e A" },
      { name: "Élève sans identifiant", cls: "3e A" },
      { id: "s3", name: "C", cls: "4e A" }
    ]
  };
  const view = filterTeacherSnapshot(source, assignments);
  assert.deepEqual(view.students.map(student => student.id), ["s1"]);
});


test("une vue enseignant partielle ne fournit ni moyenne générale, ni rang, ni bulletin", () => {
  const source = {
    ...snapshot,
    overallAverage: 14.5,
    rank: 2,
    bulletin: { official: true },
    students: [
      {
        id: "s1",
        name: "A",
        cls: "3e A",
        average: 15,
        overallAverage: 15,
        generalAverage: 15,
        trimesterAverage: 15,
        rank: 1,
        classRank: 1,
        generalRank: 1,
        bulletin: { official: true },
        bulletinData: { published: true },
        reportCard: { id: "B-1" },
        officialBulletin: true,
        moyenneGenerale: 15,
        moyenneTrimestrielle: 15,
        rang: 1,
        bulletinTrimestriel: { published: true },
        releveNotes: { id: "R-1" },
        note: "information pédagogique conservée",
        parentEmail: "parent@example.test",
        address: "Adresse privée",
        birthDate: "2012-01-01",
        medicalNote: "Donnée confidentielle",
        customAdminField: "ne pas transmettre"
      }
    ]
  };
  const view = filterTeacherSnapshot(source, assignments);
  assert.equal(view.partial, true);
  assert.equal(Object.hasOwn(view, "overallAverage"), false);
  assert.equal(Object.hasOwn(view, "rank"), false);
  assert.equal(Object.hasOwn(view, "bulletin"), false);
  assert.deepEqual(view.students[0], { id: "s1", name: "A", cls: "3e A" });
  for (const field of ["note", "parentEmail", "address", "birthDate", "medicalNote", "customAdminField"]) {
    assert.equal(Object.hasOwn(view.students[0], field), false, field);
  }
  for (const field of [
    "average", "overallAverage", "generalAverage", "trimesterAverage",
    "rank", "classRank", "generalRank", "bulletin", "bulletins",
    "bulletinData", "bulletinTrimestriel", "reportCard", "releveNotes",
    "officialBulletin", "officialResults", "academicSummary",
    "moyenne", "moyenneGenerale", "moyenneTrimestrielle", "rang"
  ]) {
    assert.equal(Object.hasOwn(view.students[0], field), false, field);
  }
});


test("les libellés de classes et matières sont comparés sans distinction de casse", () => {
  const viewAssignments = normalizeAssignments([
    { cls: "3e A", subjects: ["Mathématiques"] }
  ]);
  assert.equal(canAccessClass(viewAssignments, "3E a"), true);
  assert.equal(canAccessSubject(viewAssignments, "3E A", "mathématiques"), true);
  assert.equal(canAccessSubject(viewAssignments, "3E A", "Français"), false);
  assert.equal(authorizeTeacherMutation({
    operation: "grade.upsert",
    record: { sid: "s1", cls: "3E A", subject: "mathématiques" },
    student: { id: "s1", cls: "3e a" },
    assignments: viewAssignments
  }).allowed, true);
});


test("les matières source restent disponibles si la casse du libellé de classe varie", () => {
  const mixedCaseAssignments = normalizeAssignments([
    { cls: "3e A", subjects: ["Mathématiques"] }
  ]);
  const mixedCaseSnapshot = {
    ...snapshot,
    subjects: { "3E a": ["mathématiques", "Français"] }
  };
  const view = filterTeacherSnapshot(mixedCaseSnapshot, mixedCaseAssignments);
  assert.deepEqual(view.subjects["3e A"], ["mathématiques"]);
});


test("la vue enseignant ne transmet que les champs métier connus des notes", () => {
  const source = {
    ...snapshot,
    grades: [{
      sid: "s1",
      subject: "Mathématiques",
      term: "T1",
      coef: 2,
      note: 14,
      internalId: "secret-row-id",
      correctionComment: "commentaire privé",
      createdBy: "admin@example.test",
      arbitraryMetadata: { private: true }
    }]
  };
  const view = filterTeacherSnapshot(source, assignments);
  assert.deepEqual(view.grades, [{
    sid: "s1",
    subject: "Mathématiques",
    term: "T1",
    coef: 2,
    note: 14
  }]);
});


test("les présences générales et par matière ne transmettent que les booléens des élèves autorisés", () => {
  const source = {
    ...snapshot,
    attendance: {
      "2026-12-01": { s1: true, s2: false, s3: true, unknown: true, private: { note: "x" } },
      "2026-12-02": { s3: false }
    },
    subjectAttendance: {
      "2026-12-01": { s1: true, s2: false, s3: true, unknown: true },
      "2026-12-02": { s3: false }
    }
  };
  const view = filterTeacherSnapshot(source, assignments);
  assert.deepEqual(view.attendance, { "2026-12-01": { s1: true, s2: false } });
  assert.deepEqual(view.subjectAttendance, {});
});

test("les formats de présence non documentés sont exclus par défaut", () => {
  const source = {
    ...snapshot,
    attendance: [{ sid: "s1", date: "2026-12-01", privateMetadata: "x" }],
    subjectAttendance: [{ sid: "s1", subject: "Mathématiques", privateMetadata: "x" }]
  };
  const view = filterTeacherSnapshot(source, assignments);
  assert.deepEqual(view.attendance, {});
  assert.deepEqual(view.subjectAttendance, {});
});


test("les présences par matière sont masquées tant que leur format ne prouve pas la matière attribuée", () => {
  const source = {
    ...snapshot,
    subjectAttendance: {
      "2026-12-01": { s1: true, s2: false, s3: true }
    }
  };
  const view = filterTeacherSnapshot(source, assignments);
  assert.deepEqual(view.subjectAttendance, {});
});


test("les écritures de présence par matière restent interdites sans schéma vérifiable", () => {
  assert.deepEqual(authorizeTeacherMutation({
    operation: "subjectAttendance.upsert",
    record: { sid: "s1", subject: "Mathématiques" },
    student: { id: "s1", cls: "3e A" },
    assignments
  }), { allowed: false, reason: "operation_not_allowed" });
});
