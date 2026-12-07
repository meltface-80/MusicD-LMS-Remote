package Plugins::MallardHelper::LyrionSkin;

# MALLARD IS ONE OF LYRION'S OWN SKINS, AS MATERIAL IS (owner, 7 Dec, bug-list item 276b/c: "I want Mallard to be exactly
# what Material is, a dedicated skin with a native approach to LMS core server … not utilise material in any way").
# Lyrion takes every folder of a plugin's HTML/ as a skin (Slim::Web::Template::SkinManager): HTML/Mallard/ is ours, its
# name the string MALLARD_SKIN, so Settings → Interface → Web Interface offers "Mallard" and, chosen, Lyrion's own address
# (http://lyrion:9000/) opens the app — Lyrion's home page handler fills the skin's index.html, which inserts the app's own
# page (web/index.html, one copy). Everything else of Lyrion's (its settings, a plugin's settings) the skin leaves to
# Lyrion's Default templates (skinconfig.yml skinparents), in Mallard's look: the skin's slimserver.css and mobile.css are
# empty and its skin.css is the apps' lms-embed look, so a settings page is drawn the same in a browser as in the apps.
# The folder is "Mallard" (capital M): Lyrion reads a skin's name in any case, but our raw /mallard/… route (WebApp.pm) is
# matched first and exactly, so /mallard/ stays the app and /Mallard/… is the skin.
#   page($path)      every Lyrion page the apps open goes through the skin: /settings/… and /plugins/… become /Mallard/…,
#                    so they are never drawn by another skin (Material's, when it is the server's), whatever the server's is
#   state()          { skin, mallard } the server's web skin now
#   choose($on)      only on the owner's own tap: Mallard becomes the server's skin (the one before it is remembered), or
#                    the one before comes back (Default when there was none, or it has since gone); every change is logged.

use strict;

use constant SKIN => 'Mallard';

my $log;
sub init { $log = shift }

sub page {
	my $p = shift;
	return $p unless defined $p && !ref $p;
	return '/' . SKIN . $p if $p =~ m{^/(?:settings|plugins)/};
	return $p;
}

# [answer] as the apps engine gives it: each row's weblink to a Lyrion page goes through the skin too.
sub rows {
	my $v = shift;
	return $v unless ref $v eq 'HASH';
	for my $list (grep { ref $_ eq 'ARRAY' } $v->{rows}, (ref $v->{menu} eq 'HASH' ? $v->{menu}{rows} : undef)) {
		for my $r (@$list) { $r->{weblink} = page($r->{weblink}) if ref $r eq 'HASH' && defined $r->{weblink} }
	}
	return $v;
}

sub _prefs { Slim::Utils::Prefs::preferences('server') }
sub _mine { Slim::Utils::Prefs::preferences('plugin.mallardhelper') }
sub _isSkin { my $s = shift; defined $s && length $s && eval { Slim::Web::HTTP::getSkinManager()->isaSkin($s) } }

sub state {
	my $skin = eval { _prefs()->get('skin') } // 'Default';
	return { skin => "$skin", mallard => (lc $skin eq lc SKIN ? \1 : \0), offered => (_isSkin(SKIN) ? \1 : \0) };
}

# (1, state) once done, or (0, why).
sub choose {
	my ($on, $who) = @_;
	my $now = eval { _prefs()->get('skin') } // 'Default';
	my $mallard = lc $now eq lc SKIN;
	if ($on) {
		return (0, "Lyrion doesn't list the Mallard skin yet: restart Lyrion once after updating Mallard") unless _isSkin(SKIN);
		return (1, state()) if $mallard;
		_mine()->set('skinBefore', $now);
		_prefs()->set('skin', SKIN);
	} else {
		return (1, state()) unless $mallard;
		my $back = _mine()->get('skinBefore');
		$back = 'Default' unless _isSkin($back) && lc $back ne lc SKIN;
		_prefs()->set('skin', $back);
	}
	my $text = "Lyrion's web page: $now \x{2192} " . _prefs()->get('skin') . ($who ? " (asked by $who)" : '');
	$log->info("mallard skin: $text") if $log;
	eval { Plugins::MallardHelper::ApiDiagnostics::line('info', 'skin', $text) if Plugins::MallardHelper::ApiDiagnostics::on() };
	return (1, state());
}

1;
