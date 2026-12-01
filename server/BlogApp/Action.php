<?php
if (!defined('__TYPECHO_ROOT_DIR__')) { exit; }
require_once __DIR__ . '/Visibility.php';

class BlogApp_ApiError extends \RuntimeException {}

/** Keep core reads and writes on one connection during an API transaction. */
class BlogApp_Db extends \Typecho\Db
{
    public function selectDb(int $op) { return parent::selectDb(\Typecho\Db::WRITE); }
}

/** Exposes the core editing pipeline without its browser redirects. */
class BlogApp_PostEditor extends \Widget\Contents\Post\Edit
{
    public array $apiFields = [];

    protected function getFields(): array { return $this->apiFields; }

    public function persist(array $contents, bool $publish): int
    {
        $contents = \Widget\Contents\Post\Edit::pluginHandle()->filter('write', $contents, $this);
        if ($publish) {
            $contents['type'] = 'post';
            $this->publish($contents);
            \Widget\Contents\Post\Edit::pluginHandle()->call('finishPublish', $contents, $this);
        } else {
            $contents['type'] = 'post_draft';
            $this->save($contents);
            \Widget\Contents\Post\Edit::pluginHandle()->call('finishSave', $contents, $this);
        }
        return (int)$this->cid;
    }
}

class BlogApp_Action extends \Typecho\Widget implements \Widget\ActionInterface
{
    private \Typecho\Db $db;
    private \Widget\User $user;
    private string $tokenHash = '';
    private array $input = [];

    public function action()
    {
        header('Content-Type: application/json; charset=utf-8');
        header('Cache-Control: no-store, private');
        header('X-Content-Type-Options: nosniff');
        try {
            $original = \Typecho\Db::get();
            $this->db = new BlogApp_Db($original->getAdapterName(), $original->getPrefix());
            $this->db->addServer($original->getConfig(\Typecho\Db::WRITE)->toArray(), \Typecho\Db::READ | \Typecho\Db::WRITE);
            \Typecho\Db::set($this->db);
            $op = (string)($_GET['op'] ?? 'health');
            $method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
            if (!in_array($method, ['GET', 'POST'], true)) {
                header('Allow: GET, POST');
                $this->fail('不支持的请求方式', 405);
            }
            $write = in_array($op, ['login', 'logout', 'save', 'upload'], true);
            if (($write && $method !== 'POST') || (!$write && $method !== 'GET')) {
                $this->fail('请求方式不匹配', 405);
            }
            if ($op === 'upload') {
                $this->input = $_POST;
            } elseif ($method === 'POST') {
                $raw = file_get_contents('php://input', false, null, 0, 2097153);
                if (strlen($raw) > 2097152) { $this->fail('文章内容超过 2 MB', 413); }
                $this->input = json_decode($raw, true) ?? [];
                if (!is_array($this->input) || ($raw !== '' && json_last_error())) {
                    $this->fail('请求格式无效', 400);
                }
            }
            if ($op === 'health') {
                $this->respond(['api' => 1, 'version' => '1.0.0', 'site' => 'FmCoral']);
            }
            $this->user = \Widget\User::alloc();
            if ($op === 'login') { $this->respond($this->login()); }
            $this->authenticate();
            switch ($op) {
                case 'me': $this->respond($this->profile()); break;
                case 'logout':
                    $this->db->query($this->db->delete('table.blog_app_tokens')
                        ->where('token_hash = ?', $this->tokenHash));
                    $this->respond(['loggedOut' => true]); break;
                case 'posts': $this->respond($this->posts()); break;
                case 'post': $this->respond($this->detail((int)($_GET['id'] ?? 0))); break;
                case 'taxonomy': $this->respond($this->taxonomy()); break;
                case 'request':
                    $key = (string)($_GET['key'] ?? '');
                    $record = $this->requestRecord($key);
                    $this->respond(['found' => (bool)$record,
                        'result' => $record ? json_decode($record['response'], true) : null]); break;
                case 'save': $this->respond($this->mutation('save', fn() => $this->savePost())); break;
                case 'upload': $this->respond($this->upload()); break;
                default: $this->fail('接口不存在', 404);
            }
        } catch (BlogApp_ApiError $e) {
            $this->respond(null, $e->getCode(), $e->getMessage());
        } catch (\Throwable $e) {
            // Do not expose SQL, paths, tokens, passwords or article bodies.
            error_log('BlogApp: ' . get_class($e) . ' code=' . $e->getCode()
                . ' at=' . basename($e->getFile()) . ':' . $e->getLine());
            $this->respond(null, 500, '博客处理失败，请稍后重试');
        }
    }

    private function fail(string $message, int $status): void
    { throw new BlogApp_ApiError($message, $status); }

    private function respond($data, int $status = 200, ?string $error = null): void
    {
        \Typecho\Response::getInstance()->setStatus($status);
        http_response_code($status);
        echo json_encode(['data' => $data, 'error' => $error], JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE);
        exit;
    }

    private function login(): array
    {
        $name = trim((string)($this->input['username'] ?? ''));
        $password = (string)($this->input['password'] ?? '');
        if ($name === '' || $password === '' || strlen($name) > 200 || strlen($password) > 1024) {
            $this->fail('请输入用户名和密码', 400);
        }
        $rate = hash('sha256', ($_SERVER['REMOTE_ADDR'] ?? '') . '|' . strtolower($name));
        $this->lock('login-' . $rate);
        try {
            $row = $this->db->fetchRow($this->db->select()->from('table.blog_app_rates')->where('rate_key = ?', $rate));
            if ($row && time() - (int)$row['started'] < 600 && (int)$row['attempts'] >= 12) {
                $this->fail('登录尝试过多，请 10 分钟后重试', 429);
            }
            if (!$row || time() - (int)$row['started'] >= 600) {
                $this->db->query($this->db->delete('table.blog_app_rates')->where('rate_key = ?', $rate));
                $this->db->query($this->db->insert('table.blog_app_rates')->rows([
                    'rate_key' => $rate, 'attempts' => 1, 'started' => time()]));
            } else {
                $this->db->query($this->db->update('table.blog_app_rates')
                    ->expression('attempts', 'attempts + 1')->where('rate_key = ?', $rate));
            }
            if (!$this->user->login($name, $password, true)) { $this->fail('用户名或密码错误', 401); }
            if (!$this->user->pass('contributor', true)) { $this->fail('需要撰写或更高权限的账号', 403); }
            $token = bin2hex(random_bytes(32));
            $expires = time() + 90 * 86400;
            $this->db->query($this->db->insert('table.blog_app_tokens')->rows([
                'token_hash' => hash('sha256', $token), 'uid' => $this->user->uid,
                'credential_hash' => hash('sha256', $this->user->password),
                'expires' => $expires, 'created' => time()]));
            $this->db->query($this->db->delete('table.blog_app_rates')->where('rate_key = ?', $rate));
            $this->db->query($this->db->delete('table.blog_app_tokens')->where('expires < ?', time()));
            return ['token' => $token, 'expires' => $expires, 'user' => $this->profile()];
        } finally { $this->unlock('login-' . $rate); }
    }

    private function authenticate(): void
    {
        $header = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
        if (!preg_match('/^Bearer ([a-f0-9]{64})$/', $header, $matches)) { $this->fail('请先登录', 401); }
        $this->tokenHash = hash('sha256', $matches[1]);
        $token = $this->db->fetchRow($this->db->select()->from('table.blog_app_tokens')
            ->where('token_hash = ?', $this->tokenHash));
        if (!$token || (int)$token['expires'] <= time()) { $this->fail('登录已过期，请重新登录', 401); }
        $account = $this->db->fetchRow($this->db->select()->from('table.users')->where('uid = ?', $token['uid']));
        if (!$account || !hash_equals($token['credential_hash'], hash('sha256', $account['password']))) {
            $this->fail('账号状态已变化，请重新登录', 401);
        }
        $this->user->simpleLogin($account, true);
        if (!$this->user->pass('contributor', true)) { $this->fail('账号没有撰写权限', 403); }
    }

    private function profile(): array
    {
        $active = \Typecho\Plugin::export()['activated'] ?? [];
        $group = (string)$this->user->group;
        $labels = ['administrator' => '管理员', 'editor' => '编辑', 'contributor' => '贡献者',
            'subscriber' => '订阅者', 'visitor' => '游客'];
        return ['id' => (int)$this->user->uid, 'name' => $this->user->name,
            'screenName' => $this->user->screenName ?: $this->user->name,
            'group' => $group, 'groupLabel' => $labels[$group] ?? $group,
            // 与后台一致：编辑及以上可管理全部文章，贡献者只能管理自己的。
            'canEditAll' => $this->user->pass('editor', true),
            'loginOnly' => isset($active['LoginOnly'])];
    }

    private function taxonomy(): array
    {
        return ['categories' => $this->db->fetchAll($this->db->select('mid', 'name', 'parent')
            ->from('table.metas')->where('type = ?', 'category')->order('order', \Typecho\Db::SORT_ASC)),
            'tags' => $this->db->fetchAll($this->db->select('mid', 'name')->from('table.metas')
                ->where('type = ?', 'tag')->order('count', \Typecho\Db::SORT_DESC)->limit(300))];
    }

    /** 编辑及以上可管理全部文章，贡献者只能管理自己的。 */
    private function canEditAll(): bool
    {
        return $this->user->pass('editor', true);
    }

    private function postRow(int $id): array
    {
        $row = $this->db->fetchRow($this->db->select()->from('table.contents')
            ->where('cid = ?', $id)->where('type IN ?', ['post', 'post_draft']));
        if (!$row) { $this->fail('文章不存在', 404); }
        if (!$this->canEditAll() && (int)$row['authorId'] !== (int)$this->user->uid) {
            $this->fail('无权操作这篇文章', 403);
        }
        return $row;
    }

    private function revision(int $id): ?array
    {
        return $this->db->fetchRow($this->db->select()->from('table.contents')
            ->where('parent = ? AND type = ?', $id, 'revision')->order('cid', \Typecho\Db::SORT_DESC)->limit(1)) ?: null;
    }

    private function fields(int $id): array
    {
        $result = [];
        foreach ($this->db->fetchAll($this->db->select()->from('table.fields')
            ->where('cid = ?', $id)->order('name')) as $field) {
            $type = $field['type'];
            $value = match ($type) {
                'int' => (int)$field['int_value'], 'float' => (float)$field['float_value'],
                'json' => json_decode($field['str_value'], true), default => $field['str_value']
            };
            $result[$field['name']] = [$type, $value];
        }
        return $result;
    }

    private function relations(int $id): array
    {
        return $this->db->fetchAll($this->db->select('table.metas.mid', 'table.metas.type', 'table.metas.name')
            ->from('table.metas')->join('table.relationships', 'table.metas.mid = table.relationships.mid')
            ->where('table.relationships.cid = ?', $id)->order('table.metas.mid'));
    }

    private function version(array $row, ?array $draft): string
    {
        return hash('sha256', json_encode([$row, $draft, $this->fields((int)$row['cid']),
            $this->relations((int)$row['cid']), $draft ? $this->fields((int)$draft['cid']) : null,
            $draft ? $this->relations((int)$draft['cid']) : null]));
    }

    private function detail(int $id): array
    {
        $row = $this->postRow($id);
        $draft = $this->revision($id);
        $edit = $draft ?: $row;
        $relations = $this->relations((int)$edit['cid']);
        $fields = $this->fields((int)$edit['cid']);
        $markdown = str_starts_with($edit['text'] ?? '', '<!--markdown-->');
        $password = $edit['password'] ?? '';
        $visibility = BlogApp_Visibility::of($edit['status'] ?? null, $password);
        return ['id' => $id, 'title' => $this->decodeTitle($edit['title'] ?? ''),
            'text' => $markdown ? substr($edit['text'], 15) : ($edit['text'] ?? ''),
            'markdown' => $markdown, 'slug' => $row['slug'],
            'status' => $row['type'] === 'post_draft' ? 'draft' : $row['status'],
            'visibility' => $visibility, 'password' => $password,
            'hasRevision' => (bool)$draft, 'modified' => (int)$edit['modified'],
            'version' => $this->version($row, $draft),
            'categories' => array_values(array_map(fn($r) => (int)$r['mid'],
                array_filter($relations, fn($r) => $r['type'] === 'category'))),
            'tags' => array_values(array_column(array_filter($relations, fn($r) => $r['type'] === 'tag'), 'name')),
            'fields' => (object)$fields, 'allowComment' => (bool)$edit['allowComment'],
            'attachments' => array_map('intval', array_column($this->db->fetchAll($this->db->select('cid')
                ->from('table.contents')->where('parent = ? AND type = ?', $id, 'attachment')), 'cid'))];
    }

    /** 核心落库时会用 htmlspecialchars 转义标题，接口按原文返回给客户端。 */
    private function decodeTitle($raw): string
    {
        return html_entity_decode((string)$raw, ENT_QUOTES | ENT_HTML401, 'UTF-8');
    }

    private function posts(): array
    {
        $page = max(1, (int)($_GET['page'] ?? 1));
        $query = $this->db->select()->from('table.contents')->where('type IN ?', ['post', 'post_draft']);
        if (!$this->canEditAll()) {
            $query->where('authorId = ?', (int)$this->user->uid);
        }
        $search = mb_substr(trim((string)($_GET['q'] ?? '')), 0, 100);
        if ($search !== '') {
            // LIKE 通配符按字面量匹配，避免用户输入 % 或 _ 时命中全部文章。
            $escape = str_replace(['\\', '%', '_'], ['\\\\', '\\%', '\\_'], $search);
            $query->where('title LIKE ?', '%' . $escape . '%');
        }
        $status = $_GET['status'] ?? 'all';
        if ($status === 'draft') {
            $parents = array_map('intval', array_column($this->db->fetchAll($this->db->select('parent')
                ->from('table.contents')->where('type = ?', 'revision')), 'parent'));
            $query->where('type = ? OR cid IN ?', 'post_draft', $parents ?: [0]);
        } elseif ($status === 'published') { $query->where('type = ?', 'post'); }
        // 列表按发布时间排序，编辑旧文章不会把它顶到最前面。
        $rows = $this->db->fetchAll($query->order('created', \Typecho\Db::SORT_DESC)->limit(21)->offset(($page - 1) * 20));
        $more = count($rows) > 20;
        $items = [];
        foreach (array_slice($rows, 0, 20) as $row) {
            $draft = $this->revision((int)$row['cid']);
            $source = $draft ?: $row;
            $items[] = ['id' => (int)$row['cid'], 'title' => $this->decodeTitle($source['title'] ?? ''),
                'status' => $row['type'] === 'post_draft' ? 'draft' : $row['status'],
                'hasRevision' => (bool)$draft, 'created' => (int)($row['created'] ?? 0),
                'protected' => !empty($source['password']),
                'excerpt' => mb_substr(trim(preg_replace('/\s+/u', ' ', strip_tags($source['text'] ?? ''))), 0, 120)];
        }
        return ['items' => $items, 'hasMore' => $more, 'page' => $page];
    }

    private function savePost(): array
    {
        $id = (int)($this->input['id'] ?? 0);
        if ($id > 0) {
            $table = $this->db->getPrefix() . 'contents';
            $this->db->query("SELECT cid FROM `$table` WHERE cid=$id OR (parent=$id AND type='revision') FOR UPDATE", \Typecho\Db::WRITE);
        }
        $row = $id ? $this->postRow($id) : null;
        $draft = $id ? $this->revision($id) : null;
        if ($row && !hash_equals($this->version($row, $draft), (string)($this->input['version'] ?? ''))) {
            $this->fail('文章已在其他地方修改。本地草稿已保留，请重新载入后合并。', 409);
        }
        $source = $draft ?: $row;
        $title = trim((string)($this->input['title'] ?? ''));
        $text = (string)($this->input['text'] ?? '');
        if ($title === '' || mb_strlen($title) > 200) { $this->fail('标题须为 1–200 个字符', 422); }
        $publish = ($this->input['action'] ?? '') === 'publish';
        if (!in_array($this->input['action'] ?? '', ['publish', 'draft'], true)) { $this->fail('保存操作无效', 422); }
        $visibility = (string)($this->input['visibility'] ?? 'publish');
        $valid = ['publish', 'private', 'hidden', 'password', 'waiting'];
        if ($this->profile()['loginOnly']) { $valid[] = 'login_only'; }
        if (!in_array($visibility, $valid, true)) { $this->fail('不支持的文章可见性', 422); }
        $password = $visibility === 'password' ? (string)($this->input['password'] ?? '') : '';
        if ($visibility === 'password' && $password === '') { $this->fail('请填写文章访问密码', 422); }
        $fields = $source ? $this->fields((int)$source['cid']) : [];
        // Only editable theme fields may be changed. All unknown fields retain their types and values.
        $updates = $this->input['fields'] ?? [];
        foreach (['excerpt', 'banner', 'bannerStyle', 'bannerascover'] as $name) {
            if (isset($updates[$name])) {
                $value = is_array($updates[$name]) ? ($updates[$name][1] ?? '') : $updates[$name];
                if (!is_scalar($value) || strlen((string)$value) > 10000) { $this->fail('文章字段无效', 422); }
                $fields[$name] = ['str', (string)$value];
            }
        }
        $categories = array_map('intval', (array)($this->input['categories'] ?? []));
        foreach ($categories as $mid) {
            if (!$this->db->fetchRow($this->db->select('mid')->from('table.metas')->where('mid = ? AND type = ?', $mid, 'category'))) {
                $this->fail('分类不存在，请刷新分类列表', 422);
            }
        }
        $attachments = array_map('intval', (array)($this->input['attachments'] ?? []));
        foreach ($attachments as $cid) {
            $attachment = $this->db->fetchRow($this->db->select('parent', 'authorId')->from('table.contents')
                ->where('cid = ? AND type = ?', $cid, 'attachment'));
            if (!$attachment || !in_array((int)$attachment['parent'], [0, $id], true)
                || ((int)$attachment['parent'] === 0 && (int)$attachment['authorId'] !== (int)$this->user->uid)) {
                $this->fail('附件不属于当前文章', 422);
            }
        }
        $params = ['attachment' => $attachments];
        if ($id) { $params['cid'] = $id; }
        $editor = BlogApp_PostEditor::alloc(null, $params);
        $editor->prepare();
        $editor->apiFields = $fields;
        $contents = ['title' => $title,
            'text' => (!empty($this->input['markdown']) ? '<!--markdown-->' : '') . $text,
            'slug' => $row['slug'] ?? '', 'created' => (int)($row['created'] ?? time()),
            'visibility' => $visibility, 'password' => $password,
            'allowComment' => !empty($this->input['allowComment']) ? 1 : 0,
            'allowPing' => (int)($source['allowPing'] ?? 0), 'allowFeed' => (int)($source['allowFeed'] ?? 1),
            'category' => $categories, 'tags' => implode(',', array_map('strval', (array)($this->input['tags'] ?? [])))];
        $saved = $editor->persist($contents, $publish);
        if (!$publish) {
            // 核心会把 login_only 归一化为 publish，草稿需保留，否则重开或发布时会变成公开。
            $row = $this->db->fetchRow($this->db->select('status')
                ->from('table.contents')->where('cid = ?', $saved));
            $stored = (string)($row['status'] ?? '');
            $target = BlogApp_Visibility::draftStatus($visibility, $stored);
            if ($target !== $stored) {
                $this->db->query($this->db->update('table.contents')
                    ->rows(['status' => $target])->where('cid = ?', $saved));
            }
        }
        // 保存草稿时核心返回的是修订稿 id，接口始终以文章 id 回应。
        return $this->detail($id ?: $saved);
    }

    private function upload(): array
    {
        $file = $_FILES['file'] ?? null;
        if (!$file || $file['error'] !== UPLOAD_ERR_OK || !is_uploaded_file($file['tmp_name'])) {
            $this->fail('图片上传不完整，请重试', 422);
        }
        if ($file['size'] > 20 * 1024 * 1024) { $this->fail('图片不能超过 20 MB', 413); }
        $imageInfo = @getimagesize($file['tmp_name']);
        $mime = $imageInfo['mime'] ?? '';
        $extensions = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp', 'image/gif' => 'gif'];
        if (!isset($extensions[$mime]) || !$imageInfo) { $this->fail('请选择 JPG、PNG、WebP 或 GIF 图片', 422); }
        $file['name'] = 'mobile-' . substr(hash_file('sha256', $file['tmp_name']), 0, 20) . '.' . $extensions[$mime];
        return $this->mutation('upload:' . hash_file('sha256', $file['tmp_name']), function () use ($file) {
            $result = \Widget\Upload::uploadHandle($file);
            if (!$result) { $this->fail('博客未能保存图片，请检查附件存储', 502); }
            \Widget\Upload::pluginHandle()->call('beforeUpload', $result);
            $widget = \Widget\Upload::alloc();
            $cid = $widget->insert(['title' => $result['name'], 'slug' => $result['name'],
                'type' => 'attachment', 'status' => 'publish', 'text' => json_encode($result),
                'allowComment' => 1, 'allowPing' => 0, 'allowFeed' => 1]);
            $this->db->fetchRow($widget->select()->where('table.contents.cid = ?', $cid), [$widget, 'push']);
            \Widget\Upload::pluginHandle()->call('upload', $widget);
            return ['id' => (int)$cid, 'url' => $widget->attachment->url, 'name' => $result['name']];
        });
    }

    private function requestRecord(string $key): ?array
    {
        if (!preg_match('/^[a-zA-Z0-9_-]{16,100}$/', $key)) { $this->fail('请求标识无效', 422); }
        return $this->db->fetchRow($this->db->select()->from('table.blog_app_requests')
            ->where('request_hash = ?', hash('sha256', $this->user->uid . ':' . $key))) ?: null;
    }

    private function mutation(string $operation, callable $callback): array
    {
        $key = (string)($this->input['requestKey'] ?? '');
        $lock = 'write-' . $this->user->uid;
        $this->lock($lock);
        try {
            $hash = hash('sha256', $operation . json_encode($this->input));
            $record = $this->requestRecord($key);
            if ($record) {
                if (!hash_equals($record['body_hash'], $hash)) { $this->fail('请求标识已用于其他内容', 409); }
                return json_decode($record['response'], true);
            }
            // Content and successful retry receipt commit together on the write connection.
            $this->db->query('START TRANSACTION', \Typecho\Db::WRITE);
            try {
                // 顺手清理过期回执，避免幂等表随时间无限增长。
                $this->db->query($this->db->delete('table.blog_app_requests')
                    ->where('created < ?', time() - 30 * 86400));
                $response = $callback();
                $this->db->query($this->db->insert('table.blog_app_requests')->rows([
                    'request_hash' => hash('sha256', $this->user->uid . ':' . $key),
                    'uid' => $this->user->uid, 'body_hash' => $hash,
                    'response' => json_encode($response), 'created' => time()]));
                $this->db->query('COMMIT', \Typecho\Db::WRITE);
                return $response;
            } catch (\Throwable $e) {
                $this->db->query('ROLLBACK', \Typecho\Db::WRITE);
                throw $e;
            }
        } finally { $this->unlock($lock); }
    }

    private function lock(string $key): void
    {
        $key = 'blogapp-' . substr(hash('sha256', $key), 0, 50);
        $result = $this->db->fetchRow($this->db->query("SELECT GET_LOCK('$key', 10) AS acquired", \Typecho\Db::WRITE));
        if ((int)($result['acquired'] ?? 0) !== 1) { $this->fail('操作正在进行，请稍后重试', 503); }
    }

    private function unlock(string $key): void
    {
        $key = 'blogapp-' . substr(hash('sha256', $key), 0, 50);
        $this->db->query("SELECT RELEASE_LOCK('$key')", \Typecho\Db::WRITE);
    }
}
