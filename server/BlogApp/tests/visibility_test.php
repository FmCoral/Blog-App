<?php
/**
 * 草稿可见性回归测试，不依赖 Typecho 与数据库。
 * 运行: php server/BlogApp/tests/visibility_test.php
 */
require_once __DIR__ . '/../Visibility.php';

$failures = 0;

function check(string $name, $actual, $expected): void
{
    global $failures;
    if ($actual === $expected) {
        echo "PASS  $name\n";
        return;
    }
    $failures++;
    fwrite(STDERR, "FAIL  $name\n  期望: " . var_export($expected, true)
        . "\n  实际: " . var_export($actual, true) . "\n");
}

// 核心 checkStatus() 会把未识别的 login_only 归一化为 publish。
check('草稿保存保留仅登录可见', BlogApp_Visibility::draftStatus('login_only', 'publish'), 'login_only');
check('草稿保存沿用核心状态', BlogApp_Visibility::draftStatus('private', 'private'), 'private');
check('公开草稿不受影响', BlogApp_Visibility::draftStatus('publish', 'publish'), 'publish');
check('密码保护草稿保持核心状态', BlogApp_Visibility::draftStatus('password', 'publish'), 'publish');

check('详情返回仅登录可见', BlogApp_Visibility::of('login_only', ''), 'login_only');
check('详情优先返回密码保护', BlogApp_Visibility::of('publish', 'secret'), 'password');
check('详情返回普通状态', BlogApp_Visibility::of('draft', ''), 'draft');

$action = (string)file_get_contents(__DIR__ . '/../Action.php');
check('保存草稿应用可见性修正', strpos($action, 'BlogApp_Visibility::draftStatus') !== false, true);
check('文章详情复用可见性规则', strpos($action, 'BlogApp_Visibility::of') !== false, true);

// 权限对齐后台：贡献者及以上可登录，编辑及以上可管理全部文章。
check('贡献者也可以登录', substr_count($action, "pass('contributor', true)") === 2, true);
check('按用户组区分文章范围', strpos($action, 'private function canEditAll') !== false, true);
check('列表只含已发布文章', strpos($action, "where('status <> ?', 'waiting')") !== false, true);
check('列表支持只看我的', strpos($action, "'mine'") !== false && strpos($action, 'authorId = ?') !== false, true);
check('非编辑不能操作他人文章', strpos($action, '无权操作这篇文章') !== false, true);

echo $failures ? "\n$failures 项失败\n" : "\n全部通过\n";
exit($failures ? 1 : 0);
