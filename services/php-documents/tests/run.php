<?php
declare(strict_types=1);
require_once __DIR__.'/../src/DocumentRenderer.php';
use EduKongo\Documents\DocumentRenderer;
$count=0;
$assert=static function(bool $ok,string $label) use (&$count): void {
    $count++; if (!$ok) { fwrite(STDERR,"ÉCHEC: ".$label.PHP_EOL); exit(1); }
};
$html=DocumentRenderer::bulletin([
 'school'=>['name'=>'École de test'],
 'student'=>['name'=>'<script>alert(1)</script>','class'=>'3e'],
 'school_year'=>'2026-2027','term'=>'Trimestre 1','document_title'=>'BULLETIN DU 1ER TRIMESTRE','subtitle'=>'Édition personnalisée',
 'overall_average'=>14.25,
 'subjects'=>[['name'=>'Mathématiques','assignments'=>[12,14,16],'composition'=>15,'average'=>14.25,'coefficient'=>2]]
]);
$assert(str_contains($html,'École de test'),'nom école');
$assert(!str_contains($html,'<script>alert(1)</script>'),'échappement HTML');
$assert(str_contains($html,'14,25'),'moyenne officielle fournie par EduKongo');
$assert(str_contains($html,'BULLETIN DU 1ER TRIMESTRE'),'titre bulletin configurable');
$assert(str_contains($html,'Édition personnalisée'),'sous-titre personnalisable');
$partial=DocumentRenderer::bulletin(['subjects'=>[['name'=>'Français','assignments'=>[12,null,15],'composition'=>14,'average'=>null]],'overall_average'=>null]);
$assert(str_contains($partial,'Résultat incomplet'),'note manquante non convertie en zéro');
$assert(str_contains($partial,'Moyenne officielle'),'mention explicite du résultat métier');
$partialWithOfficialAverage=DocumentRenderer::bulletin([
 'subjects'=>[['name'=>'Français','assignments'=>[12,null,15],'composition'=>14,'average'=>null]],
 'overall_average'=>13.75
]);
$assert(str_contains($partialWithOfficialAverage,'13,75 / 20'),'moyenne générale officielle conservée malgré une note individuelle absente');
$assert(str_contains($partialWithOfficialAverage,'Incomplet'),'note individuelle absente reste signalée sans recalcul documentaire');
$malformedList = DocumentRenderer::bulletin(['subjects'=>[['name'=>'Sciences','assignments'=>[1=>12,2=>14,3=>16],'composition'=>15,'average'=>14]]]);
$assert(str_contains($malformedList,'Résultat incomplet'),'notes à index non séquentiel refusées');
$invalidSubjectRejected = false;
try { DocumentRenderer::bulletin(['subjects'=>[['name'=>'Mathématiques'], 'ligne invalide']]); }
catch (InvalidArgumentException) { $invalidSubjectRejected = true; }
$assert($invalidSubjectRejected,'ligne de matière invalide refusée');
$receipt=DocumentRenderer::receipt(['school'=>['name'=>'École test'],'student'=>['name'=>'Élève'],'payment'=>['amount'=>5000,'currency'=>'FCFA','reference'=>'EK-LOCAL-001','document_title'=>'REÇU PARTIEL']]);
$assert(str_contains($receipt,'5 000 FCFA'),'montant reçu');
$assert(str_contains($receipt,'REÇU PARTIEL'),'titre reçu configurable');
$assert(str_contains($receipt,'SAISIE LOCALE'),'mention reçu non certifié');
$failed=false;
try { DocumentRenderer::receipt(['payment'=>['amount'=>0]]); } catch (InvalidArgumentException) { $failed=true; }
$assert($failed,'montant nul refusé');
$configured=DocumentRenderer::bulletin([
 'configuration'=>['kind'=>'bulletin','label'=>'Bulletin personnalisé','sections'=>['identity','grades'],'fields'=>['homework'=>false,'composition'=>false,'average'=>true,'weightedAverage'=>true,'coefficient'=>false,'subject'=>true],'labels'=>['subject'=>'Unité d’enseignement','average'=>'Résultat']],
 'school'=>['name'=>'Établissement config'],
 'student'=>['name'=>'Élève config','class'=>'2e'],
 'subjects'=>[['name'=>'Sciences','assignments'=>[10,12,14],'composition'=>15,'average'=>13,'coefficient'=>2]],
 'overall_average'=>13
]);
$assert(str_contains($configured,'Bulletin personnalisé'),'nom de modèle configurable');
$assert(str_contains($configured,'Unité d’enseignement'),'libellé de colonne configurable');
$assert(str_contains($configured,'Résultat'),'libellé moyenne configurable');
$assert(!str_contains($configured,'Devoir 1'),'colonnes de devoir désactivables');
$assert(!str_contains($configured,'Composition</th>'),'composition masquable');
$assert(!str_contains($configured,'Coef.</th>'),'coefficient masquable');
$invalidConfigRejected=false;
try { DocumentRenderer::bulletin(['configuration'=>['sections'=>['script']],'subjects'=>[['name'=>'X','assignments'=>[1,2,3],'composition'=>4,'average'=>3]]]); }
catch (InvalidArgumentException) { $invalidConfigRejected=true; }
$assert($invalidConfigRejected,'rubrique non autorisée refusée');
$receiptConfigured=DocumentRenderer::receipt([
 'configuration'=>['kind'=>'receipt','label'=>'REÇU D’INSCRIPTION','sections'=>['school','student','amount'],'fields'=>['date'=>false,'payer'=>false,'method'=>false,'amount'=>true,'signatures'=>false]],
 'school'=>['name'=>'École config'],'student'=>['name'=>'Élève config'],'payment'=>['amount'=>15000,'currency'=>'FCFA','date'=>'2026-12-29','payer'=>'Parent','method'=>'MTN']
]);
$assert(str_contains($receiptConfigured,'REÇU D’INSCRIPTION'),'modèle de reçu configurable');
$assert(str_contains($receiptConfigured,'15 000 FCFA'),'montant visible selon configuration');
$assert(!str_contains($receiptConfigured,'2026-12-29'),'champ date désactivable');
$assert(!str_contains($receiptConfigured,'Parent'),'champ payeur désactivable');
$examOnly=DocumentRenderer::bulletin([
 'configuration'=>['kind'=>'bulletin','label'=>'Relevé d’examen','sections'=>['identity','examResults','summary','jury'],'fields'=>['appreciation'=>false]],
 'student'=>['name'=>'Candidat'],
 'subjects'=>[['name'=>'Épreuve','assignments'=>[null,null,null],'composition'=>null,'average'=>null]],
 'overall_average'=>16.5,
 'examResults'=>'Session officielle',
 'jury'=>'Décision à délibérer'
]);
$assert(str_contains($examOnly,'16,50 / 20'),'modèle examen conserve la moyenne officielle sans exiger les devoirs');
$assert(!str_contains($examOnly,'<table>'),'modèle examen masque le tableau des devoirs');
$assert(str_contains($examOnly,'Session officielle'),'rubrique examen personnalisée');
echo $count.' tests PHP réussis.'.PHP_EOL;
