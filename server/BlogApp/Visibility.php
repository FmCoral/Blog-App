<?php
/**
 * 草稿可见性规则，与 Typecho、数据库无关，便于单独测试。
 *
 * 核心的 checkStatus() 只认识 publish/private/hidden/waiting，
 * 会把插件扩展的 login_only 归一化为 publish，草稿需要显式保留。
 */
final class BlogApp_Visibility
{
    /** 草稿或修订稿落库后应保存的状态；$coreStatus 为核心归一化后的实际状态。 */
    public static function draftStatus(string $visibility, string $coreStatus): string
    {
        return $visibility === 'login_only' ? 'login_only' : $coreStatus;
    }

    /** 文章行对外的可见性：密码保护优先，其次数据库状态。 */
    public static function of(?string $status, string $password): string
    {
        return $password !== '' ? 'password' : (string)$status;
    }
}
