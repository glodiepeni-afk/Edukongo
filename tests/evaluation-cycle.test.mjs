import test from "node:test";
import assert from "node:assert/strict";
import { calculateEvaluationCycle } from "../src/evaluation-cycle.mjs";

const complete = {
  name: "Mathématiques",
  assignments: [12, 14, 16],
  composition: 18,
  coefficient: 2
};

test("aucune évaluation ne produit aucune moyenne", () => {
  const result = calculateEvaluationCycle({ status: "not_started", subjects: [complete] });
  assert.equal(result.overallAverage, null);
  assert.equal(result.publishable, false);
  assert.equal(result.subjects[0].average, null);
});

test("une évaluation en cours conserve les notes absentes sans les remplacer par zéro", () => {
  const result = calculateEvaluationCycle({
    status: "in_progress",
    subjects: [{ ...complete, assignments: [12, null, 16] }]
  });
  assert.equal(result.subjects[0].average, null);
  assert.equal(result.subjects[0].missingCount, 1);
  assert.equal(result.overallAverage, null);
  assert.equal(result.publishable, false);
});

test("une évaluation complète calcule la moyenne sur quatre notes", () => {
  const result = calculateEvaluationCycle({ status: "in_progress", subjects: [complete] });
  assert.equal(result.subjects[0].average, 15);
  assert.equal(result.overallAverage, 15);
  assert.equal(result.publishable, false);
});

test("à la clôture, les notes manquantes deviennent zéro", () => {
  const result = calculateEvaluationCycle({
    status: "closed",
    subjects: [{ ...complete, assignments: [12, null, 16], composition: null }]
  });
  assert.equal(result.subjects[0].average, 7);
  assert.equal(result.overallAverage, 7);
  assert.equal(result.publishable, true);
  assert.equal(result.subjects[0].missingCount, 2);
});

test("les matières dispensées sont exclues du calcul sans modifier leurs notes", () => {
  const result = calculateEvaluationCycle({
    status: "closed",
    subjects: [complete, { name: "EPS", assignments: [18, 18, 18], composition: 18, dispense: true }]
  });
  assert.equal(result.overallAverage, 15);
  assert.equal(result.subjects[1].dispense, true);
  assert.equal(result.subjects[1].average, null);
});

test("les coefficients pondèrent la moyenne générale", () => {
  const result = calculateEvaluationCycle({
    status: "closed",
    subjects: [
      { ...complete, coefficient: 2 },
      { name: "Histoire", assignments: [10, 10, 10], composition: 10, coefficient: 1 }
    ]
  });
  assert.equal(result.overallAverage, 40 / 3);
});

test("les notes hors barème et coefficients invalides sont refusés", () => {
  assert.throws(() => calculateEvaluationCycle({
    status: "closed", subjects: [{ ...complete, assignments: [21, 10, 10] }]
  }), RangeError);
  assert.throws(() => calculateEvaluationCycle({
    status: "closed", subjects: [{ ...complete, coefficient: 0 }]
  }), RangeError);
});


test("une liste de devoirs fournie dans un format invalide est rejetée", () => {
  for (const assignments of [null, {}, "12,14,16", 12]) {
    assert.throws(() => calculateEvaluationCycle({
      status: "in_progress",
      subjects: [{ ...complete, assignments }]
    }), TypeError);
  }
});

test("un état inconnu est refusé", () => {
  assert.throws(() => calculateEvaluationCycle({ status: "published" }), TypeError);
});


test("une note composée uniquement d'espaces reste absente et ne devient pas zéro avant clôture", () => {
  const result = calculateEvaluationCycle({
    status: "in_progress",
    subjects: [{ ...complete, assignments: [12, "   ", 16] }]
  });
  assert.equal(result.subjects[0].average, null);
  assert.equal(result.subjects[0].missingCount, 1);
  assert.equal(result.overallAverage, null);
});


test("les valeurs non scalaires ne sont pas converties silencieusement en notes ou coefficients", () => {
  for (const invalid of [true, false, [], [12], {}]) {
    assert.throws(() => calculateEvaluationCycle({
      status: "closed",
      subjects: [{ ...complete, assignments: [invalid, 14, 16] }]
    }), RangeError);
    assert.throws(() => calculateEvaluationCycle({
      status: "closed",
      subjects: [{ ...complete, coefficient: invalid }]
    }), RangeError);
  }
});

test("les notes numériques transmises sous forme de texte restent acceptées", () => {
  const result = calculateEvaluationCycle({
    status: "closed",
    subjects: [{ ...complete, assignments: ["12", "14", "16"], composition: "18", coefficient: "2" }]
  });
  assert.equal(result.subjects[0].average, 15);
  assert.equal(result.overallAverage, 15);
});

test("les notes NaN, infinies et négatives sont refusées", () => {
  for (const invalid of [NaN, Infinity, -Infinity, -0.01, "NaN", "Infinity", "-1"]) {
    assert.throws(() => calculateEvaluationCycle({
      status: "closed",
      subjects: [{ ...complete, assignments: [invalid, 14, 16] }]
    }), RangeError);
  }
});

test("les coefficients NaN, infinis et négatifs sont refusés", () => {
  for (const invalid of [NaN, Infinity, -Infinity, -0.01, "NaN", "Infinity", "-1"]) {
    assert.throws(() => calculateEvaluationCycle({
      status: "closed",
      subjects: [{ ...complete, coefficient: invalid }]
    }), RangeError);
  }
});

test("une matière dispensée incomplète ne bloque pas les moyennes des autres matières", () => {
  const result = calculateEvaluationCycle({
    status: "in_progress",
    subjects: [
      complete,
      { name: "EPS", assignments: [null, null, null], composition: null, dispense: true }
    ]
  });
  assert.equal(result.subjects[0].average, 15);
  assert.equal(result.subjects[1].average, null);
  assert.equal(result.overallAverage, 15);
  assert.equal(result.publishable, false);
});

test("une clôture composée uniquement de matières dispensées ne publie aucune moyenne", () => {
  const result = calculateEvaluationCycle({
    status: "closed",
    subjects: [
      { name: "EPS", assignments: [18, 18, 18], composition: 18, dispense: true }
    ]
  });
  assert.equal(result.overallAverage, null);
  assert.equal(result.publishable, false);
});


test("un cycle non démarré refuse les matières et listes de devoirs mal formées", () => {
  for (const subject of [null, [], {}, { name: " " }, { name: 12 }, { name: {} }, { name: [] }]) {
    assert.throws(() => calculateEvaluationCycle({
      status: "not_started",
      subjects: [subject]
    }), TypeError);
  }
  for (const assignments of [null, {}, "12,14,16", 12, [10, 11, 12, 13]]) {
    assert.throws(() => calculateEvaluationCycle({
      status: "not_started",
      subjects: [{ name: "Mathématiques", assignments }]
    }), TypeError);
  }
});
