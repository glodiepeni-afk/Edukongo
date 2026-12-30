/**
 * Politique de périmètre pour les opérations pédagogiques du personnel.
 * Les affectations passées ici doivent provenir d'une source serveur fiable.
 * Ce module ne remplace pas les contrôles d'identité/établissement en base.
 */
const key = value => typeof value === "string" ? value.trim() : "";

export function normalizeAssignments(assignments = []) {
  if (!Array.isArray(assignments)) throw new TypeError("Affectations invalides.");
  const classes = new Set();
  const subjects = new Map();
  for (const item of assignments) {
    if (!item || typeof item !== "object" || Array.isArray(item)) {
      throw new TypeError("Affectation invalide.");
    }
    const cls = key(item.cls);
    if (!cls) throw new TypeError("Classe d'affectation manquante.");
    classes.add(cls);
    if (!subjects.has(cls)) subjects.set(cls, new Set());
    const list = Array.isArray(item.subjects) ? item.subjects : [];
    for (const subject of list) {
      const name = key(subject);
      if (!name) throw new TypeError("Matière d'affectation invalide.");
      subjects.get(cls).add(name);
    }
  }
  return { classes, subjects };
}

export function canAccessClass(assignments, cls) {
  return assignments.classes.has(key(cls));
}

export function canAccessSubject(assignments, cls, subject) {
  const className = key(cls);
  const subjectName = key(subject);
  return assignments.classes.has(className) &&
    Boolean(subjectName) &&
    (assignments.subjects.get(className)?.has(subjectName) ?? false);
}

/**
 * Construit une vue minimale d'enseignant. Les données source doivent déjà
 * être autorisées pour le même établissement par le serveur appelant.
 */
export function filterTeacherSnapshot(snapshot, assignments) {
  if (!snapshot || typeof snapshot !== "object") throw new TypeError("Instantané invalide.");
  const students = Array.isArray(snapshot.students) ? snapshot.students : [];
  const allowedStudents = students.filter(student => canAccessClass(assignments, student?.cls));
  const allowedIds = new Set(allowedStudents.map(student => key(student?.id)).filter(Boolean));

  const grades = (Array.isArray(snapshot.grades) ? snapshot.grades : []).filter(row =>
    allowedIds.has(key(row?.sid)) &&
    canAccessSubject(assignments, row?.cls ?? allowedStudents.find(s => key(s.id) === key(row?.sid))?.cls, row?.subject)
  );
  const subjectAttendance = (Array.isArray(snapshot.subjectAttendance) ? snapshot.subjectAttendance : []).filter(row =>
    allowedIds.has(key(row?.sid)) &&
    canAccessSubject(assignments, row?.cls ?? allowedStudents.find(s => key(s.id) === key(row?.sid))?.cls, row?.subject)
  );
  // Le format historique des présences est un objet { date: { studentId: value } }.
  // Conserver ce format évite de transformer silencieusement les présences en liste vide.
  let attendance;
  if (Array.isArray(snapshot.attendance)) {
    attendance = snapshot.attendance.filter(row =>
      allowedIds.has(key(row?.sid)) &&
      canAccessClass(assignments, row?.cls ?? allowedStudents.find(s => key(s.id) === key(row?.sid))?.cls)
    );
  } else if (snapshot.attendance && typeof snapshot.attendance === "object") {
    attendance = Object.fromEntries(
      Object.entries(snapshot.attendance)
        .filter(([, daily]) => daily && typeof daily === "object" && !Array.isArray(daily))
        .map(([date, daily]) => [
          date,
          Object.fromEntries(Object.entries(daily).filter(([studentId]) => allowedIds.has(key(studentId))))
        ])
        .filter(([, daily]) => Object.keys(daily).length > 0)
    );
  } else {
    attendance = [];
  }
  const subjects = Object.fromEntries(
    [...assignments.classes].map(cls => [cls,
      (Array.isArray(snapshot.subjects?.[cls]) ? snapshot.subjects[cls] : [])
        .filter(subject => canAccessSubject(assignments, cls, subject))
    ])
  );
  return { students: allowedStudents, grades, attendance, subjectAttendance, subjects };
}

/**
 * Autorise une opération ciblée, jamais le remplacement d'une collection entière.
 * record doit être résolu/validé côté serveur et lié à un élève existant.
 */
export function authorizeTeacherMutation({ operation, record, student, assignments } = {}) {
  if (!["grade.upsert", "attendance.upsert", "subjectAttendance.upsert"].includes(operation)) {
    return { allowed: false, reason: "operation_not_allowed" };
  }
  if (!record || typeof record !== "object" || !student || typeof student !== "object") {
    return { allowed: false, reason: "invalid_record" };
  }
  if (key(record.sid) !== key(student.id)) return { allowed: false, reason: "student_mismatch" };
  if (!canAccessClass(assignments, student.cls)) return { allowed: false, reason: "class_not_assigned" };

  if (operation === "grade.upsert" || operation === "subjectAttendance.upsert") {
    if (!canAccessSubject(assignments, student.cls, record.subject)) {
      return { allowed: false, reason: "subject_not_assigned" };
    }
  }
  if (record.cls && key(record.cls) !== key(student.cls)) {
    return { allowed: false, reason: "class_mismatch" };
  }
  return { allowed: true, reason: null };
}
