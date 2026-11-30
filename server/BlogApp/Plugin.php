<?php
/**
 * FmCoral Android publishing API. Tokens are separate from browser sessions.
 *
 * @package BlogApp
 * @author FmCoral
 * @version 1.0.0
 * @since 1.3.0
 * @link https://github.com/FmCoral/Blog-App
 */
if (!defined('__TYPECHO_ROOT_DIR__')) { exit; }

class BlogApp_Plugin implements \Typecho\Plugin\PluginInterface
{
    public static function activate()
    {
        $db = \Typecho\Db::get();
        $prefix = $db->getPrefix();
        if (!preg_match('/^[a-zA-Z0-9_]+$/', $prefix)
            || stripos($db->getAdapterName(), 'mysql') === false) {
            throw new \Typecho\Plugin\Exception('BlogApp requires MySQL.');
        }
        $tables = [
            'tokens' => 'token_hash CHAR(64) PRIMARY KEY, uid INT UNSIGNED NOT NULL,
                credential_hash CHAR(64) NOT NULL, expires BIGINT NOT NULL, created BIGINT NOT NULL,
                INDEX user_tokens (uid)',
            'requests' => 'request_hash CHAR(64) PRIMARY KEY, uid INT UNSIGNED NOT NULL,
                body_hash CHAR(64) NOT NULL, response MEDIUMTEXT NOT NULL, created BIGINT NOT NULL',
            'rates' => 'rate_key CHAR(64) PRIMARY KEY, attempts INT NOT NULL, started BIGINT NOT NULL'
        ];
        foreach ($tables as $name => $schema) {
            $db->query("CREATE TABLE IF NOT EXISTS `{$prefix}blog_app_{$name}` ($schema)
                ENGINE=InnoDB DEFAULT CHARSET=utf8mb4", \Typecho\Db::WRITE);
        }
        \Utils\Helper::addAction('blog-app', 'BlogApp_Action');
        return 'BlogApp API enabled. Use HTTPS and an editor/administrator account.';
    }

    public static function deactivate()
    {
        \Utils\Helper::removeAction('blog-app');
        // Revoke all mobile sessions, but preserve content and retry records.
        \Typecho\Db::get()->query(\Typecho\Db::get()->delete('table.blog_app_tokens'));
    }

    public static function config(\Typecho\Widget\Helper\Form $form) {}
    public static function personalConfig(\Typecho\Widget\Helper\Form $form) {}
}
