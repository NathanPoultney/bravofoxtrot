<?php
// Bloom Survivors online play: WebRTC signalling by room code.
//
// Browsers can't find each other on their own, so before a peer-to-peer
// connection exists they swap a connection offer and answer through here.
// Once connected, all game traffic goes directly between the browsers and
// this script is no longer involved.
//
// Rooms are small JSON files in ./rooms/ (blocked from the web by .htaccess)
// and are deleted after 30 minutes without activity.
//
// Actions (POST, JSON body or form fields):
//   host                         -> { code, token }
//   join   code                  -> { peer, token }
//   send   code token to data    -> { ok }   to = "host" or a peer id
//   poll   code token            -> { messages: [ { from, data } ] }
//   close  code token            -> { ok }

declare(strict_types=1);

header('Content-Type: application/json');
header('Cache-Control: no-store');

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // no 0/O or 1/I
const CODE_LENGTH = 4;
const MAX_PEERS = 3;
const MAX_DATA = 24000;       // bytes per message (an SDP is a few KB)
const MAX_QUEUE = 32;         // messages waiting per mailbox
const ROOM_TTL = 30 * 60;     // seconds without activity

function fail(int $status, string $message): void
{
    http_response_code($status);
    echo json_encode(['error' => $message]);
    exit;
}

function rooms_dir(): string
{
    $dir = __DIR__ . '/rooms';
    if (!is_dir($dir)) {
        if (!@mkdir($dir, 0700, true) && !is_dir($dir)) {
            fail(500, 'cannot create rooms folder');
        }
        file_put_contents($dir . '/.htaccess', "Require all denied\nDeny from all\n");
        file_put_contents($dir . '/index.html', '');
    }
    return $dir;
}

function room_path(string $code): string
{
    return rooms_dir() . '/' . hash('sha256', $code) . '.json';
}

function valid_code(string $code): bool
{
    if (strlen($code) !== CODE_LENGTH) {
        return false;
    }
    for ($i = 0; $i < CODE_LENGTH; $i++) {
        if (strpos(CODE_ALPHABET, $code[$i]) === false) {
            return false;
        }
    }
    return true;
}

function new_token(): string
{
    return bin2hex(random_bytes(16));
}

// Runs $fn on a room's data with the file locked; saves what $fn returns as
// the room (or deletes the room when it returns null)
function with_room(string $code, callable $fn)
{
    $path = room_path($code);
    if (!file_exists($path)) {
        fail(404, 'no game with that code');
    }
    $handle = fopen($path, 'c+');
    if ($handle === false) {
        fail(500, 'cannot open room');
    }
    flock($handle, LOCK_EX);
    $room = json_decode((string) stream_get_contents($handle), true);
    if (!is_array($room) || time() - ($room['touched'] ?? 0) > ROOM_TTL) {
        flock($handle, LOCK_UN);
        fclose($handle);
        @unlink($path);
        fail(404, 'no game with that code');
    }
    $result = null;
    $updated = $fn($room, $result);
    if ($updated === null) {
        flock($handle, LOCK_UN);
        fclose($handle);
        @unlink($path);
    } else {
        $updated['touched'] = time();
        ftruncate($handle, 0);
        rewind($handle);
        fwrite($handle, json_encode($updated));
        fflush($handle);
        flock($handle, LOCK_UN);
        fclose($handle);
    }
    return $result;
}

function cleanup_old_rooms(): void
{
    foreach (glob(rooms_dir() . '/*.json') ?: [] as $file) {
        if (time() - (int) @filemtime($file) > ROOM_TTL) {
            @unlink($file);
        }
    }
}

// Who is calling: "host" or a peer id
function caller(array $room, string $token): string
{
    if (hash_equals($room['host_token'], $token)) {
        return 'host';
    }
    foreach ($room['peers'] as $id => $peer) {
        if (hash_equals($peer['token'], $token)) {
            return (string) $id;
        }
    }
    fail(403, 'not in this game');
    return '';
}

// -----------------------------------------------------------------------------

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    fail(405, 'POST only');
}
$raw = file_get_contents('php://input', false, null, 0, MAX_DATA + 4096);
$input = json_decode((string) $raw, true);
if (!is_array($input)) {
    $input = $_POST;
}
$action = (string) ($input['action'] ?? '');
$code = strtoupper((string) ($input['code'] ?? ''));
$token = (string) ($input['token'] ?? '');

switch ($action) {
    case 'host':
        cleanup_old_rooms();
        for ($attempt = 0; $attempt < 50; $attempt++) {
            $code = '';
            for ($i = 0; $i < CODE_LENGTH; $i++) {
                $code .= CODE_ALPHABET[random_int(0, strlen(CODE_ALPHABET) - 1)];
            }
            $path = room_path($code);
            $handle = @fopen($path, 'x'); // fails if the code is taken
            if ($handle === false) {
                continue;
            }
            $token = new_token();
            fwrite($handle, json_encode([
                'touched' => time(),
                'host_token' => $token,
                'next_peer' => 1,
                'peers' => new stdClass(),
                'mail' => ['host' => []],
            ]));
            fclose($handle);
            echo json_encode(['code' => $code, 'token' => $token]);
            exit;
        }
        fail(503, 'no free codes, try again');

    case 'join':
        if (!valid_code($code)) {
            fail(400, 'codes are 4 letters or numbers');
        }
        echo json_encode(with_room($code, function (array $room, &$result) {
            $peers = (array) $room['peers'];
            if (count($peers) >= MAX_PEERS) {
                fail(409, 'that game is full');
            }
            $id = (string) $room['next_peer'];
            $room['next_peer']++;
            $token = new_token();
            $peers[$id] = ['token' => $token];
            $room['peers'] = $peers;
            $room['mail'][$id] = [];
            $result = ['peer' => $id, 'token' => $token];
            return $room;
        }));
        exit;

    case 'send':
        if (!valid_code($code)) {
            fail(400, 'bad code');
        }
        $to = (string) ($input['to'] ?? '');
        $data = $input['data'] ?? null;
        $encoded = json_encode($data);
        if ($encoded === false || strlen($encoded) > MAX_DATA) {
            fail(413, 'message too large');
        }
        echo json_encode(with_room($code, function (array $room, &$result) use ($token, $to, $data) {
            $room['peers'] = (array) $room['peers'];
            $from = caller($room, $token);
            // Peers only talk to the host; the host talks to any peer
            if ($from !== 'host' && $to !== 'host') {
                fail(403, 'peers can only message the host');
            }
            if (!isset($room['mail'][$to])) {
                fail(404, 'no such player');
            }
            if (count($room['mail'][$to]) >= MAX_QUEUE) {
                array_shift($room['mail'][$to]);
            }
            $room['mail'][$to][] = ['from' => $from, 'data' => $data];
            $result = ['ok' => true];
            return $room;
        }));
        exit;

    case 'poll':
        if (!valid_code($code)) {
            fail(400, 'bad code');
        }
        echo json_encode(with_room($code, function (array $room, &$result) use ($token) {
            $room['peers'] = (array) $room['peers'];
            $who = caller($room, $token);
            $result = ['messages' => $room['mail'][$who] ?? []];
            $room['mail'][$who] = [];
            return $room;
        }));
        exit;

    case 'close':
        if (!valid_code($code)) {
            fail(400, 'bad code');
        }
        echo json_encode(with_room($code, function (array $room, &$result) use ($token) {
            $room['peers'] = (array) $room['peers'];
            $who = caller($room, $token);
            $result = ['ok' => true];
            if ($who === 'host') {
                return null; // the room goes away with its host
            }
            unset($room['peers'][$who], $room['mail'][$who]);
            return $room;
        }));
        exit;
}

fail(400, 'unknown action');
