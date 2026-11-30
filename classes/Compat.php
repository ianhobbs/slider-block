<?php

namespace IanHobbs\Slider;

use Kirby\Cms\App;

/**
 * The one place that knows which Kirby is running.
 *
 * 3.x runs on Kirby 6 only: its Panel bundle is built for Kirby 6's Vue 3
 * Panel and can't load in Kirby 5's Vue 2 one. Kirby 5 sites keep Slider
 * Block 2.x. Composer installs are stopped by the `conflict` rule in
 * composer.json; this covers ZIP and git-clone installs, which Composer never
 * sees, so the plugin switches itself off instead of breaking the Panel.
 */
final class Compat
{
    /** The Kirby major version 3.x runs on */
    public const KIRBY = 6;

    private static string|null $version = null;

    /** Kirby's version, e.g. "6.0.0" */
    public static function version(): string
    {
        return self::$version ??= (string)App::version();
    }

    public static function major(): int
    {
        return (int)self::version();
    }

    public static function supported(): bool
    {
        return self::major() === self::KIRBY;
    }

    /** Why the plugin switched itself off, for the error log */
    public static function message(): string
    {
        $message = '[slider-block] Slider Block 3.x runs on Kirby ' . self::KIRBY . ' only. This site runs Kirby ' . self::version() . ', so the plugin is switched off.';

        if (self::major() === 5) {
            $message .= ' Kirby 5 sites need Slider Block 2.x (composer require ianhobbs/slider-block:^2.0).';
        }

        return $message;
    }
}
