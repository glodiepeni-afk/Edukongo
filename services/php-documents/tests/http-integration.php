<?php
declare(strict_types=1);

$token = 'integration-test-secret';
putenv('EDUKONGO_DOCUMENT_API_TOKEN=' . $token);
$port = 18765;
$public = __DIR__ . '/../public';
$log = fopen('php://temp', 'w+');
$process = proc_open(
    [PHP_BINARY, '-S', '127.0.0.1:' . $port, '-t', $public],
    [0 => ['pipe', 'r'], 1 => $log, 2 => $log],
    $pipes
);
if (!is_resource($process)) {
    fwrite(STDERR, "Impossible de démarrer le serveur PHP de test.\n");
    exit(1);
}
fclose($pipes[0]);

$stop = static function () use ($process, $log): void {
    proc_terminate($process);
    proc_close($process);
    fclose($log);
};
$ready = false;
for ($i = 0; $i < 40; $i++) {
    $socket = @fsockopen('127.0.0.1', $port, $errno, $errstr, 0.1);
    if ($socket !== false) {
        fclose($socket);
        $ready = true;
        break;
    }
    usleep(100000);
}
if (!$ready) {
    $stop();
    fwrite(STDERR, "Le serveur PHP de test n'a pas démarré.\n");
    exit(1);
}

$count = 0;
$assert = static function (bool $condition, string $label) use (&$count): void {
    $count++;
    if (!$condition) {
        fwrite(STDERR, "ÉCHEC HTTP: " . $label . PHP_EOL);
        exit(1);
    }
};
$request = static function (string $method, string $body = '', array $headers = []) use ($port): array {
    $context = stream_context_create(['http' => [
        'method' => $method,
        'header' => implode("\r\n", $headers),
        'content' => $body,
        'ignore_errors' => true,
        'timeout' => 5,
    ]]);
    $response = @file_get_contents('http://127.0.0.1:' . $port . '/index.php', false, $context);
    $status = 0;
    foreach ($http_response_header ?? [] as $header) {
        if (preg_match('/^HTTP\/\S+\s+(\d{3})/', $header, $matches)) {
            $status = (int) $matches[1];
            break;
        }
    }
    return [$status, $response === false ? '' : $response];
};

try {
    [$status] = $request('GET');
    $assert($status === 405, 'GET refusé');
    [$status] = $request('POST', '{}', ['Content-Type: application/json']);
    $assert($status === 401, 'jeton absent refusé');
    [$status] = $request('POST', '{}', ['Content-Type: application/json', 'Authorization: Bearer mauvais']);
    $assert($status === 401, 'jeton incorrect refusé');
    [$status] = $request('POST', '{}', ['Authorization: Bearer ' . $token, 'Content-Type: text/plain']);
    $assert($status === 415, 'type de contenu non JSON refusé');
    [$status] = $request('POST', '{json invalide', ['Authorization: Bearer ' . $token, 'Content-Type: application/json']);
    $assert($status === 400, 'JSON invalide refusé');
    [$status] = $request('POST', str_repeat('x', 262145), ['Authorization: Bearer ' . $token, 'Content-Type: application/json']);
    $assert($status === 413, 'corps trop volumineux refusé');

    $payload = json_encode([
        'type' => 'receipt',
        'document' => [
            'school' => ['name' => 'École intégration'],
            'student' => ['name' => '<script>alert(1)</script>'],
            'payment' => ['amount' => 2500, 'currency' => 'FCFA', 'document_title' => 'Reçu de test'],
        ],
    ], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    [$status, $body] = $request('POST', $payload, [
        'Authorization: Bearer ' . $token,
        'Content-Type: application/json',
    ]);
    $assert($status === 200, 'document valide accepté');
    $decoded = json_decode($body, true);
    $assert(is_array($decoded) && isset($decoded['html']), 'HTML retourné dans JSON');
    $assert(!str_contains($decoded['html'] ?? '', '<script>alert(1)</script>'), 'contenu HTML malveillant échappé');
} finally {
    $stop();
}

echo $count . " tests HTTP d'intégration réussis." . PHP_EOL;
