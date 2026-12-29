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
echo $count.' tests PHP réussis.'.PHP_EOL;
