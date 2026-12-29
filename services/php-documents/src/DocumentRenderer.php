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
    private static function configuration(array $data, string $kind): array {
        $config = $data['configuration'] ?? [];
        if (!is_array($config) || (isset($config['kind']) && $config['kind'] !== $kind)) throw new \InvalidArgumentException('Configuration documentaire invalide.');
        $allowedSections = $kind === 'bulletin'
            ? ['identity','grades','summary','attendance','council','signatures','teacherNotes','examResults','jury','generalSubjects','professionalSubjects','practicalWork','internship']
            : ['school','receiptNumber','payer','student','payment','amount','paidTotal','balance','signatures','settlementStatus','fees','schoolYear','dueDate','payments'];
        $allowedFields = $kind === 'bulletin'
            ? ['subject','homework','composition','average','coefficient','weightedAverage','rank','appreciation','teacher','competency','practical','exam']
            : ['receiptNumber','date','payer','student','class','schoolYear','feeLabel','amount','amountWords','currency','method','transactionReference','paidBefore','paidTotal','balance','status','cashier','signatures'];
        $sections = $config['sections'] ?? $allowedSections;
        $fields = $config['fields'] ?? array_fill_keys($allowedFields, true);
        $labels = $config['labels'] ?? [];
        if (!is_array($sections) || !$sections) throw new \InvalidArgumentException('Rubriques documentaires invalides.');
        foreach ($sections as $section) if (!is_string($section) || !in_array($section, $allowedSections, true)) throw new \InvalidArgumentException('Rubriques documentaires invalides.');
        if (count($sections) !== count(array_unique($sections))) throw new \InvalidArgumentException('Rubriques documentaires invalides.');
        if (!is_array($fields) || array_diff(array_keys($fields), $allowedFields)) throw new \InvalidArgumentException('Champs documentaires invalides.');
        foreach ($fields as $enabled) if (!is_bool($enabled)) throw new \InvalidArgumentException('Activation de champ invalide.');
        if (!is_array($labels) || array_diff(array_keys($labels), $allowedFields)) throw new \InvalidArgumentException('Libellés documentaires invalides.');
        foreach ($labels as $label) if (!is_string($label) || strlen($label) > 320) throw new \InvalidArgumentException('Libellé trop long.');
        return ['sections'=>$sections, 'fields'=>$fields, 'labels'=>$labels, 'label'=>is_string($config['label'] ?? null) ? $config['label'] : ''];
    }
    private static function enabled(array $config, string $field): bool {
        return ($config['fields'][$field] ?? true) === true;
    }
    private static function label(array $config, string $field, string $fallback): string {
        return self::e(trim((string)($config['labels'][$field] ?? '')) ?: $fallback);
    }
    private static function hasSection(array $config, string $section): bool {
        return in_array($section, $config['sections'], true);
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
        $config = self::configuration($data, 'bulletin');
        $school = is_array($data['school'] ?? null) ? $data['school'] : [];
        $student = is_array($data['student'] ?? null) ? $data['student'] : [];
        $subjects = is_array($data['subjects'] ?? null) ? $data['subjects'] : [];
        if (!$subjects) throw new \InvalidArgumentException('Le bulletin doit contenir au moins une matière.');
        $rows=''; $complete=true;
        foreach ($subjects as $subject) {
            if (!is_array($subject)) throw new \InvalidArgumentException('Chaque matière doit être un objet valide.');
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
        $gradesRequired = self::hasSection($config, 'grades');
        $overallText=(!$gradesRequired || $complete) && self::score($overall)?number_format((float)$overall,2,',',' ').' / 20':'Résultat incomplet';
        $title=self::e(trim((string)($data['document_title'] ?? '')) ?: ($config['label'] ?: 'BULLETIN SCOLAIRE'));
        $subtitle=trim((string)($data['subtitle']??''));
        $subtitleHtml=$subtitle!==''?'<p class="muted" style="text-align:center">'.self::e($subtitle).'</p>':'';
        $meta = '';
        if (self::hasSection($config,'identity')) {
            $meta = '<section class="meta"><div><strong>Élève :</strong> '.self::field($student,'name').'</div>';
            if (self::enabled($config,'rank')) $meta .= '<div><strong>Matricule :</strong> '.self::field($student,'student_number').'</div>';
            $meta .= '<div><strong>Classe :</strong> '.self::field($student,'class').'</div><div><strong>Année scolaire :</strong> '.self::field($data,'school_year').'</div><div><strong>Période :</strong> '.self::field($data,'term').'</div><div><strong>Cycle / secteur :</strong> '.self::field($data,'program').'</div></section>';
        }
        $table = '';
        if (self::hasSection($config,'grades')) {
            $headers = '<th>'.self::label($config,'subject','Matière').'</th>';
            if (self::enabled($config,'homework')) for ($i=1;$i<=3;$i++) $headers .= '<th>'.self::e('Devoir '.$i).'</th>';
            if (self::enabled($config,'composition')) $headers .= '<th>'.self::label($config,'composition','Composition').'</th>';
            if (self::enabled($config,'average') || self::enabled($config,'weightedAverage')) $headers .= '<th>'.self::label($config,'average','Moyenne officielle').'</th>';
            if (self::enabled($config,'coefficient')) $headers .= '<th>'.self::label($config,'coefficient','Coef.').'</th>';
            $table = '<table><thead><tr>'.$headers.'</tr></thead><tbody>';
            foreach ($subjects as $subject) {
                $cells = '<td>'.self::field($subject,'name','Matière').'</td>';
                if (self::enabled($config,'homework')) for ($i=0;$i<3;$i++) {
                    $value=is_array($subject['assignments']??null)?($subject['assignments'][$i]??null):null;
                    $cells .= '<td>'.(self::score($value)?number_format((float)$value,2,',',' '):'—').'</td>';
                }
                if (self::enabled($config,'composition')) $cells .= '<td>'.(self::score($subject['composition']??null)?number_format((float)$subject['composition'],2,',',' '):'—').'</td>';
                if (self::enabled($config,'average') || self::enabled($config,'weightedAverage')) $cells .= '<td>'.(self::score($subject['average']??null)?number_format((float)$subject['average'],2,',',' '):'Incomplet').'</td>';
                if (self::enabled($config,'coefficient')) $cells .= '<td>'.(is_numeric($subject['coefficient']??null)&&(float)$subject['coefficient']>0?self::e($subject['coefficient']):'—').'</td>';
                $table .= '<tr>'.$cells.'</tr>';
            }
            $table .= '</tbody></table>';
        }
        $summary = '';
        if (self::hasSection($config,'summary')) $summary = '<div class="summary"><strong>Moyenne générale officielle :</strong> '.$overallText;
        if (self::hasSection($config,'summary') && self::enabled($config,'appreciation')) $summary .= '<br><strong>'.self::label($config,'appreciation','Appréciation').':</strong> '.self::field($data,'remark','Non renseignée');
        if (self::hasSection($config,'summary')) $summary .= '<p class="muted">Les moyennes affichées sont calculées par EduKongo. Le moteur documentaire ne recalcule aucune note ni moyenne. La décision de passage relève du conseil de classe et de l’établissement.</p></div>';
        $extra = '';
        foreach (['attendance'=>'Assiduité','council'=>'Conseil de classe','teacherNotes'=>'Notes des enseignants','examResults'=>'Résultats d’examen','jury'=>'Jury','generalSubjects'=>'Matières générales','professionalSubjects'=>'Matières professionnelles','practicalWork'=>'Travaux pratiques','internship'=>'Stage'] as $section=>$caption) {
            $value = $data[$section] ?? null;
            if (self::hasSection($config,$section) && (is_string($value) || is_numeric($value)) && trim((string)$value) !== '') $extra .= '<p><strong>'.self::e($caption).' :</strong> '.self::e($value).'</p>';
        }
        $signatures = self::hasSection($config,'signatures') ? '<div class="signatures"><div>Le titulaire / professeur principal</div><div>La direction</div></div>' : '';
        $body=self::header($school).'<h2>'.$title.'</h2>'.$subtitleHtml.$meta.$table.$summary.$extra.$signatures;
        return self::page($title,$body);
    }
    public static function receipt(array $data): string {
        $config=self::configuration($data,'receipt');
        $school=is_array($data['school']??null)?$data['school']:[];
        $student=is_array($data['student']??null)?$data['student']:[];
        $payment=is_array($data['payment']??null)?$data['payment']:[];
        $amount=$payment['amount']??null;
        if (!is_numeric($amount)||!is_finite((float)$amount)||(float)$amount<=0) throw new \InvalidArgumentException('Le montant du reçu doit être supérieur à zéro.');
        $currency=trim((string)($payment['currency']??'FCFA'));
        $title=self::e(trim((string)($payment['document_title'] ?? '')) ?: ($config['label'] ?: 'REÇU DE PAIEMENT'));
        $meta = '<section class="meta">';
        if (self::hasSection($config,'receiptNumber') && self::enabled($config,'receiptNumber')) $meta .= '<div><strong>'.self::label($config,'receiptNumber','Référence locale').':</strong> '.self::field($payment,'reference','À attribuer').'</div>';
        if (self::enabled($config,'date')) $meta .= '<div><strong>'.self::label($config,'date','Date').':</strong> '.self::field($payment,'date').'</div>';
        if (self::hasSection($config,'student') && self::enabled($config,'student')) $meta .= '<div><strong>'.self::label($config,'student','Élève').':</strong> '.self::field($student,'name').'</div>';
        if (self::enabled($config,'class')) $meta .= '<div><strong>Classe :</strong> '.self::field($student,'class').'</div>';
        if (self::hasSection($config,'payer') && self::enabled($config,'payer')) $meta .= '<div><strong>'.self::label($config,'payer','Payeur').':</strong> '.self::field($payment,'payer').'</div>';
        if (self::hasSection($config,'payment') && self::enabled($config,'method')) $meta .= '<div><strong>'.self::label($config,'method','Mode').':</strong> '.self::field($payment,'method').'</div>';
        $meta .= '</section>';
        $summary = '';
        if (self::hasSection($config,'payment') || self::hasSection($config,'amount') || self::hasSection($config,'fees')) {
            $summary = '<div class="summary">';
            if (self::enabled($config,'feeLabel')) $summary .= '<strong>Motif :</strong> '.self::field($payment,'purpose');
            if (self::hasSection($config,'amount') && self::enabled($config,'amount')) $summary .= '<h2 style="text-align:left">Montant enregistré : '.number_format((float)$amount,0,',',' ').' '.self::e($currency).'</h2>';
            if (self::enabled($config,'transactionReference')) $summary .= '<strong>Référence de transaction :</strong> '.self::field($payment,'transaction_reference','Non renseignée');
            if (self::hasSection($config,'paidTotal') && self::enabled($config,'paidTotal')) $summary .= '<p><strong>Total payé :</strong> '.self::field($payment,'paid_total','Non renseigné').'</p>';
            if (self::hasSection($config,'balance') && self::enabled($config,'balance')) $summary .= '<p><strong>Solde restant :</strong> '.self::field($payment,'balance','Non renseigné').'</p>';
            $summary .= '</div>';
        }
        $notice = '<div class="notice"><strong>SAISIE LOCALE · NON CERTIFIÉE.</strong> Ce document atteste uniquement qu’une saisie a été enregistrée dans EduKongo. Il ne confirme aucun encaissement bancaire ou Mobile Money et ne constitue pas une quittance officielle. La validation doit être vérifiée auprès du service compétent.</div>';
        $signatures = self::hasSection($config,'signatures') && self::enabled($config,'signatures') ? '<div class="signatures"><div>Le caissier</div><div>Le responsable de l’établissement</div></div>' : '';
        $body=self::header($school).'<h2>'.$title.'</h2>'.$meta.$summary.$notice.$signatures;
        return self::page($title,$body);
    }
}
