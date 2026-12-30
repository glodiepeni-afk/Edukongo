/**
 * Politique de périmètre pour les opérations pédagogiques du personnel.
 * Les affectations passées ici doivent provenir d'une source serveur fiable.
 * Ce module ne remplace pas les contrôles d'identité/établissement en base.
 */
const key = value => typeof value === "string" ? value.trim() : "";
// Les libellés de classe et de matière sont comparés sans distinction de casse.
// Les identifiants d'élèves, eux, restent strictement sensibles à la casse.
const labelKey = value => key(value).normalize("NFKC").toLowerCase();

export function normalizeAssignments(assignments = []) {
  if (!Array.isArray(assignments)) throw new TypeError("Affectations invalides.");
  const classes = new Set();
  const subjects = new Map();
  for (const item of assignments) {
    if (!item || typeof item !== "object" || Array.isArray(item)) {
      throw new TypeError("Affectation invalide.");
    }
    const displayClass = key(item.cls);
    const cls = labelKey(displayClass);
    if (!cls) throw new TypeError("Classe d'affectation manquante.");
    const existingClass = [...classes].find(value => labelKey(value) === cls);
    const className = existingClass ?? displayClass;
    classes.add(className);
    if (!subjects.has(cls)) subjects.set(cls, new Set());
    if (item.subjects !== undefined && !Array.isArray(item.subjects)) {
      throw new TypeError("La liste des matières est invalide.");
    }
    const list = item.subjects ?? [];
    for (const subject of list) {
      const name = labelKey(subject);
      if (!name) throw new TypeError("Matière d'affectation invalide.");
      subjects.get(cls).add(name);
    }
  }
  return { classes, subjects };
}

export function canAccessClass(assignments, cls) {
  const target = labelKey(cls);
  return Boolean(target) && [...(assignments?.classes ?? [])].some(value => labelKey(value) === target);
}

export function canAccessSubject(assignments, cls, subject) {
  const className = labelKey(cls);
  const subjectName = labelKey(subject);
  return canAccessClass(assignments, className) &&
    Boolean(subjectName) &&
    (assignments.subjects.get(className)?.has(subjectName) ?? false);
}

/**
 * Construit une vue minimale d'enseignant. Les données source doivent déjà
 * être autorisées pour le même établissement par le serveur appelant.
 */
export function filterTeacherSnapshot(snapshot, assignments) {
  if (!snapshot || typeof snapshot !== "object" || Array.isArray(snapshot)) {
    throw new TypeError("Instantané invalide.");
  }
  if (!assignments?.classes || !assignments?.subjects) {
    throw new TypeError("Affectations non validées.");
  }
  const students = Array.isArray(snapshot.students) ? snapshot.students : [];
  const seenStudentIds = new Set();
  for (const student of students) {
    const id = key(student?.id);
    if (!id) continue;
    if (seenStudentIds.has(id)) {
      throw new TypeError("Identifiants d'élèves ambigus dans l'instantané.");
    }
    seenStudentIds.add(id);
  }
  // Une vue enseignant est volontairement partielle : elle ne doit jamais
  // transporter de résultats globaux ou de documents officiels calculés ailleurs.
  // Ne jamais transmettre toutes les propriétés d'un élève par défaut :
  // le snapshot peut contenir des coordonnées familiales ou des métadonnées
  // administratives ajoutées par d'autres parcours.
  const teacherStudentFields = ["id", "name", "cls"];
  const allowedStudents = students
    .filter(student => key(student?.id) && canAccessClass(assignments, student?.cls))
    .map(student => Object.fromEntries(
      teacherStudentFields
        .filter(field => Object.hasOwn(student, field))
        .map(field => [field, student[field]])
    ));
  const studentsById = new Map(
    allowedStudents.map(student => [key(student?.id), student]).filter(([id]) => id)
  );
  const allowedIds = new Set(studentsById.keys());
  const matchesStudentClass = row => {
    const student = studentsById.get(key(row?.sid));
    return Boolean(student) && (!row?.cls || labelKey(row.cls) === labelKey(student.cls));
  };

  const gradeFields = ["sid", "subject", "term", "coef", "note"];
  const grades = (Array.isArray(snapshot.grades) ? snapshot.grades : [])
    .filter(row =>
      matchesStudentClass(row) &&
      canAccessSubject(assignments, studentsById.get(key(row.sid)).cls, row?.subject)
    )
    .map(row => Object.fromEntries(
      gradeFields
        .filter(field => Object.hasOwn(row, field))
        .map(field => [field, row[field]])
    ));
  // Les formats actifs sont des objets { date: { studentId: boolean } }.
  // Les valeurs non booléennes et les formats de lignes non documentés sont exclus.
  const filterDailyMarks = source => {
    if (!source || typeof source !== "object" || Array.isArray(source)) return {};
    return Object.fromEntries(
      Object.entries(source)
        .filter(([, daily]) => daily && typeof daily === "object" && !Array.isArray(daily))
        .map(([date, daily]) => [
          date,
          Object.fromEntries(
            Object.entries(daily).filter(([studentId, mark]) =>
              allowedIds.has(key(studentId)) && typeof mark === "boolean"
            )
          )
        ])
        .filter(([, daily]) => Object.keys(daily).length > 0)
    );
  };
  const attendance = filterDailyMarks(snapshot.attendance);
  // Le format historique ne porte aucun identifiant de matière : impossible de\n  // prouver le périmètre matière. Refuser la transmission plutôt que divulguer\n  // les présences d’une matière non attribuée. Un schéma explicite sera requis.\n  const subjectAttendance = {};
  const sourceSubjects = snapshot.subjects && typeof snapshot.subjects === "object" && !Array.isArray(snapshot.subjects)
    ? snapshot.subjects
    : {};
  const subjects = Object.fromEntries(
    [...assignments.classes].map(cls => {
      const sourceClass = Object.keys(sourceSubjects).find(name => labelKey(name) === labelKey(cls));
      const classSubjects = sourceClass ? sourceSubjects[sourceClass] : [];
      return [cls,
        (Array.isArray(classSubjects) ? classSubjects : [])
          .filter(subject => canAccessSubject(assignments, cls, subject))
      ];
    })
  );
  return { partial: true, students: allowedStudents, grades, attendance, subjectAttendance, subjects };
}

/**
 * Autorise une opération ciblée, jamais le remplacement d'une collection entière.
 * record doit être résolu/validé côté serveur et lié à un élève existant.
 */
export function authorizeTeacherMutation({ operation, record, student, assignments } = {}) {
  if (!["grade.upsert", "attendance.upsert", "subjectAttendance.upsert"].includes(operation)) {
    return { allowed: false, reason: "operation_not_allowed" };
  }
  if (!record || typeof record !== "object" || Array.isArray(record) ||
      !student || typeof student !== "object" || Array.isArray(student)) {
    return { allowed: false, reason: "invalid_record" };
  }
  if (!assignments?.classes || !assignments?.subjects) {
    return { allowed: false, reason: "assignments_unavailable" };
  }
  const recordStudentId = key(record.sid);
  const actualStudentId = key(student.id);
  if (!recordStudentId || !actualStudentId) {
    return { allowed: false, reason: "student_id_missing" };
  }
  if (recordStudentId !== actualStudentId) return { allowed: false, reason: "student_mismatch" };
  if (!canAccessClass(assignments, student.cls)) return { allowed: false, reason: "class_not_assigned" };

  if (record.cls && labelKey(record.cls) !== labelKey(student.cls)) {
    return { allowed: false, reason: "class_mismatch" };
  }
  if (operation === "grade.upsert" || operation === "subjectAttendance.upsert") {
    if (!canAccessSubject(assignments, student.cls, record.subject)) {
      return { allowed: false, reason: "subject_not_assigned" };
    }
  }
  return { allowed: true, reason: null };
}
