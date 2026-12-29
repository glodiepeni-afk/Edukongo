<?php
declare(strict_types=1);
namespace EduKongo\Documents;

final class DocumentRenderer
{
    private static function e(mixed $v): string { return htmlspecialchars((string)($v ?? ''), ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8'); }
    private static function field(array $a, string $k, string $fallback = '—'): string {
        $v = trim((string)($a[$k] ?? '')); return self::e($v !== '' ? $v : $fallback);
    }
    private static function score(mixed $value): bool {
        return is_numeric($value) && is_finite((float)$value) && (float)$value >= 0 && (float)$value <= 20;
    }
    private static function page(string $title, string $body): string {
        return '<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>'.self::e($title).'</title><style>
        *{box-sizing:border-box}body{margin:0;padding:24px;background:#eef2f7;color:#172033;font-family:Arial,sans-serif}.sheet{max-width:900px;margin:auto;background:white;padding:34px;border:1px solid #dce3ed}
        .school{text-align:center;border-bottom:3px solid #173b67;padding-bottom:16px;margin-bottom:22px}.school h1{font-size:22px;margin:0 0 6px;color:#173b67}.school p{margin:3px;color:#526176;font-size:12px}
        h2{text-align:center;font-size:18px;margin:18px 0;color:#173b67}.meta{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:8px 20px;margin:18px 0;font-size:13px}
        table{width:100%;border-collapse:collapse;margin:18px 0;font-size:12px}th,td{border:1px solid #cbd5e1;padding:9px;text-align:left}th{background:#edf3f9;color:#173b67}
        .summary{margin:16px 0;padding:12px;background:#f4f7fb;border-left:4px solid #2d659d}.notice{margin-top:18px;padding:10px;border:1px solid #b45309;background:#fff8eb;color:#78350f;font-size:11px}
        .signatures{display:flex;justify-content:space-between;gap:30px;margin-top:45px;font-size:12px}.signatures div{width:42%;border-top:1px solid #64748b;padding-top:8px;text-align:center}.muted{color:#64748b;font-size:11px}
        .actions{max-width:900px;margin:0 auto 12px;text-align:right}.actions button{padding:10px 16px;background:#173b67;color:white;border:0;border-radius:6px}
        @media print{body{padding:0;background:white}.sheet{border:0;max-width:none;padding:12mm}.actions{display:none}@page{size:A4;margin:10mm}}@media(max-width:600px){body{padding:8px}.sheet{padding:16px}.meta{grid-template-columns:1fr}}
        </style></head><body><div class="actions"><button onclick="window.print()">Imprimer / Enregistrer en PDF</button></div><main class="sheet">'.$body.'</main></body></html>';
    }
    private static function header(array $school): string {
        return '<header class="school"><h1>'.self::field($school,'name','Nom de l’établissement').'</h1><p>'.self::field($school,'address','').'</p><p>'.self::field($school,'phone','').' · '.self::field($school,'email','').'</p></header>';
    }
    public static function bulletin(array $data): string {
        $school = is_array($data['school'] ?? null) ? $data['school'] : [];
        $student = is_array($data['student'] ?? null) ? $data['student'] : [];
        $subjects = is_array($data['subjects'] ?? null) ? $data['subjects'] : [];
        if (!$subjects) throw new \InvalidArgumentException('Le bulletin doit contenir au moins une matière.');
        $rows=''; $complete=true;
        foreach ($subjects as $subject) {
            if (!is_array($subject)) throw new \\InvalidArgumentException('Chaque matière doit être un objet valide.');
            $assignments=$subject['assignments'] ?? null;
            $composition=$subject['composition'] ?? null;
            $coefficient=$subject['coefficient'] ?? 1;
            $average=$subject['average'] ?? null;
            $valid=is_array($assignments) && array_is_list($assignments) && count($assignments)===3 &&
                count(array_filter($assignments, static fn($n)=>self::score($n)))===3 &&
                self::score($composition) && is_numeric($coefficient) &&
                is_finite((float)$coefficient) && (float)$coefficient>0 && self::score($average);
            if (!$valid) $complete=false;
            $assignmentCells='';
            for ($i=0;$i<3;$i++) {
                $value=is_array($assignments)?($assignments[$i]??null):null;
                $assignmentCells.='<td>'.(self::score($value)?number_format((float)$value,2,',',' '):'—').'</td>';
            }
            $rows.='<tr><td>'.self::field($subject,'name','Matière').'</td>'.$assignmentCells.
                '<td>'.(self::score($composition)?number_format((float)$composition,2,',',' '):'—').'</td>'.
                '<td>'.(self::score($average)?number_format((float)$average,2,',',' '):'Incomplet').'</td>'.
                '<td>'.(is_numeric($coefficient)&&(float)$coefficient>0?self::e($coefficient):'—').'</td></tr>';
        }
        if ($rows==='') throw new \InvalidArgumentException('Aucune matière exploitable.');
        $overall=$data['overall_average']??null;
        $overallText=$complete&&self::score($overall)?number_format((float)$overall,2,',',' ').' / 20':'Résultat incomplet';
        $title=self::field($data,'document_title','BULLETIN SCOLAIRE');
        $subtitle=trim((string)($data['subtitle']??''));
        $subtitleHtml=$subtitle!==''?'<p class="muted" style="text-align:center">'.self::e($subtitle).'</p>':'';
        $body=self::header($school).'<h2>'.$title.'</h2>'.$subtitleHtml.'<section class="meta">
        <div><strong>Élève :</strong> '.self::field($student,'name').'</div><div><strong>Matricule :</strong> '.self::field($student,'student_number').'</div>
        <div><strong>Classe :</strong> '.self::field($student,'class').'</div><div><strong>Année scolaire :</strong> '.self::field($data,'school_year').'</div>
        <div><strong>Période :</strong> '.self::field($data,'term').'</div><div><strong>Cycle / secteur :</strong> '.self::field($data,'program').'</div></section>
        <table><thead><tr><th>Matière</th><th>Devoir 1</th><th>Devoir 2</th><th>Devoir 3</th><th>Composition</th><th>Moyenne officielle</th><th>Coef.</th></tr></thead><tbody>'.$rows.'</tbody></table>
        <div class="summary"><strong>Moyenne générale officielle :</strong> '.$overallText.'<br><strong>Appréciation :</strong> '.self::field($data,'remark','Non renseignée').'<p class="muted">Les moyennes affichées sont calculées par EduKongo. Le moteur documentaire ne recalcule aucune note ni moyenne. La décision de passage relève du conseil de classe et de l’établissement.</p></div>
        <div class="signatures"><div>Le titulaire / professeur principal</div><div>La direction</div></div>';
        return self::page($title,$body);
    }
    public static function receipt(array $data): string {
        $school=is_array($data['school']??null)?$data['school']:[];
        $student=is_array($data['student']??null)?$data['student']:[];
        $payment=is_array($data['payment']??null)?$data['payment']:[];
        $amount=$payment['amount']??null;
        if (!is_numeric($amount)||!is_finite((float)$amount)||(float)$amount<=0) throw new \InvalidArgumentException('Le montant du reçu doit être supérieur à zéro.');
        $currency=trim((string)($payment['currency']??'FCFA'));
        $title=self::field($payment,'document_title','REÇU DE PAIEMENT');
        $body=self::header($school).'<h2>'.$title.'</h2><section class="meta">
        <div><strong>Référence locale :</strong> '.self::field($payment,'reference','À attribuer').'</div><div><strong>Date :</strong> '.self::field($payment,'date').'</div>
        <div><strong>Élève :</strong> '.self::field($student,'name').'</div><div><strong>Classe :</strong> '.self::field($student,'class').'</div>
        <div><strong>Payeur :</strong> '.self::field($payment,'payer').'</div><div><strong>Mode :</strong> '.self::field($payment,'method').'</div></section>
        <div class="summary"><strong>Motif :</strong> '.self::field($payment,'purpose').'<h2 style="text-align:left">Montant enregistré : '.number_format((float)$amount,0,',',' ').' '.self::e($currency).'</h2>
        <strong>Référence de transaction :</strong> '.self::field($payment,'transaction_reference','Non renseignée').'</div>
        <div class="notice"><strong>SAISIE LOCALE · NON CERTIFIÉE.</strong> Ce document atteste uniquement qu’une saisie a été enregistrée dans EduKongo. Il ne confirme aucun encaissement bancaire ou Mobile Money et ne constitue pas une quittance officielle. La validation doit être vérifiée auprès du service compétent.</div>
        <div class="signatures"><div>Le caissier</div><div>Le responsable de l’établissement</div></div>';
        return self::page($title,$body);
    }
}
