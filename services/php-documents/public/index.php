<?php
declare(strict_types=1);
use EduKongo\Documents\DocumentRenderer;
require_once __DIR__.'/../src/DocumentRenderer.php';
header('Content-Type: application/json; charset=utf-8');
header('X-Content-Type-Options: nosniff');
header('Cache-Control: no-store');
function respond(int $status,array $payload): never {
    http_response_code($status);
    echo json_encode($payload,JSON_UNESCAPED_UNICODE|JSON_UNESCAPED_SLASHES);
    exit;
}
if ($_SERVER['REQUEST_METHOD']!=='POST') { header('Allow: POST'); respond(405,['error'=>'Méthode non autorisée.']); }
$expected=(string)(getenv('EDUKONGO_DOCUMENT_API_TOKEN')?:'');
$provided=preg_replace('/^Bearer\s+/i','',(string)($_SERVER['HTTP_AUTHORIZATION']??''));
if ($expected===''||$provided===''||!hash_equals($expected,$provided)) respond(401,['error'=>'Authentification requise.']);
$type=strtolower(trim(explode(';',(string)($_SERVER['CONTENT_TYPE']??''))[0]));
if ($type!=='application/json') respond(415,['error'=>'Le contenu doit être au format JSON.']);
$raw=file_get_contents('php://input');
if ($raw===false||strlen($raw)>262144) respond(413,['error'=>'Requête trop volumineuse.']);
$data=json_decode($raw,true);
if (!is_array($data)) respond(400,['error'=>'JSON invalide.']);
try {
    $document=is_array($data['document']??null)?$data['document']:[];
    $html=match($data['type']??'') {
        'bulletin'=>DocumentRenderer::bulletin($document),
        'receipt'=>DocumentRenderer::receipt($document),
        default=>throw new InvalidArgumentException('Type de document non pris en charge.')
    };
    respond(200,['html'=>$html,'format'=>'text/html; charset=utf-8']);
} catch (InvalidArgumentException $e) {
    respond(422,['error'=>$e->getMessage()]);
} catch (Throwable $e) {
    error_log('EduKongo document renderer: '.$e->getMessage());
    respond(500,['error'=>'Impossible de générer le document.']);
}
