/**
 * Règles pures du cycle d'évaluation EduKongo.
 * Aucun accès aux données ni calcul n'est persisté par ce module.
 */
const isBlank = value => value === null || value === undefined || (typeof value === "string" && value.trim() === "");

function validMark(value) {
  if (isBlank(value)) return null;
  if (typeof value !== "number" && typeof value !== "string") return null;
  const number = Number(value);
  return Number.isFinite(number) && number >= 0 && number <= 20 ? number : null;
}

function validCoefficient(value) {
  if (isBlank(value)) return 1;
  if (typeof value !== "number" && typeof value !== "string") return null;
  const number = Number(value);
  return Number.isFinite(number) && number > 0 ? number : null;
}

/**
 * status: not_started | in_progress | closed
 * subjects: [{ id, name, coefficient, dispense, assignments:[a,b,c], composition }]
 * Les notes absentes deviennent zéro uniquement lorsque status === "closed".
 */
export function calculateEvaluationCycle({ status, subjects = [] } = {}) {
  if (!["not_started", "in_progress", "closed"].includes(status)) {
    throw new TypeError("État d'évaluation invalide.");
  }
  if (!Array.isArray(subjects)) throw new TypeError("La liste des matières est invalide.");
  // Valider la structure même avant le démarrage : un état vide ne doit pas
  // masquer une matière ou une liste de devoirs mal formée.
  for (const subject of subjects) {
    if (!subject || typeof subject !== "object" || Array.isArray(subject)) {
      throw new TypeError("Une matière est invalide.");
    }
    if (typeof subject.name !== "string" || !subject.name.trim()) {
      throw new TypeError("Chaque matière doit avoir un nom textuel valide.");
    }
    if (subject.assignments !== undefined && !Array.isArray(subject.assignments)) {
      throw new TypeError("La liste des devoirs est invalide.");
    }
    if ((subject.assignments ?? []).length > 3) {
      throw new TypeError("Une matière ne peut avoir que trois devoirs.");
    }
  }

  if (status === "not_started") {
    return {
      status,
      publishable: false,
      overallAverage: null,
      subjects: subjects.map(subject => ({
        id: subject?.id ?? null,
        name: String(subject?.name ?? ""),
        dispense: subject?.dispense === true,
        average: null,
        complete: false,
        missingCount: 4
      }))
    };
  }

  let weightedTotal = 0;
  let coefficientTotal = 0;
  let allComplete = true;
  let evaluatedCount = 0;

  const rows = subjects.map(subject => {
    if (!subject || typeof subject !== "object" || Array.isArray(subject)) {
      throw new TypeError("Une matière est invalide.");
    }
    const name = subject.name.trim();
    if (!name) throw new TypeError("Chaque matière doit avoir un nom textuel valide.");

    if (subject.assignments !== undefined && !Array.isArray(subject.assignments)) {
      throw new TypeError("La liste des devoirs est invalide.");
    }
    const assignments = subject.assignments ?? [];
    if (assignments.length > 3) throw new TypeError("Une matière ne peut avoir que trois devoirs.");
    const raw = [0, 1, 2].map(index => assignments[index]);
    raw.push(subject.composition);
    const missingCount = raw.filter(isBlank).length;
    const invalidCount = raw.filter(value => !isBlank(value) && validMark(value) === null).length;
    if (invalidCount) throw new RangeError("Une note doit être comprise entre 0 et 20.");

    const dispense = subject.dispense === true;
    const coefficient = validCoefficient(subject.coefficient);
    if (coefficient === null) throw new RangeError("Le coefficient doit être supérieur à zéro.");

    if (dispense) {
      return { id: subject.id ?? null, name, dispense: true, average: null, complete: missingCount === 0, missingCount };
    }

    const complete = missingCount === 0;
    allComplete = allComplete && complete;
    let average = null;
    if (status === "closed" || complete) {
      const values = raw.map(validMark).map(value => value ?? 0);
      average = values.reduce((sum, value) => sum + value, 0) / 4;
      weightedTotal += average * coefficient;
      coefficientTotal += coefficient;
      evaluatedCount++;
    }

    return { id: subject.id ?? null, name, dispense: false, average, complete, missingCount };
  });

  const overallAverage = evaluatedCount > 0 && (status === "closed" || allComplete)
    ? weightedTotal / coefficientTotal
    : null;

  return {
    status,
    publishable: status === "closed" && evaluatedCount > 0,
    overallAverage,
    subjects: rows
  };
}
