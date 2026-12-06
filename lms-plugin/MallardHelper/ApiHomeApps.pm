package Plugins::MallardHelper::ApiHomeApps;

# A PLUGIN'S PAGE ON HOME (owner, 6 Dec, bug-list item 270: "a tap and hold on one of these Qobuz tabs shows an option to
# add to the home screen as a carousel … the title of the carousel will be the same as the Qobuz tab"):
#   POST /mallard/api/home/apps/add { tag, title, image_path, index }   the tab added (settings homeApps, Settings.pm),
#                                    its row at the top of Home's layout, switched on; answered as settings/home-rows is
#   GET  /mallard/api/home/app?id=&zone=&count=   its albums: { installed, title, page, rows }, the rows as Apps draws them
#   POST /mallard/api/apps/act-all { tokens: [...], zone_or_output_id }   rows' play/add/insert tokens run in order (a
#                                    selection's or the page's Play all / Play next / Add all to queue): { ok, done, failed }
# Nothing the engine hands out is a bookmark (tokens live 30 minutes, item ids are places in Lyrion's feed cache), so the
# tab is FOUND AGAIN at every read, walked from the app's top page as ApiLbForYou walks its feed: by its picture (the
# plugin's own icon file, the same in every language) and title, its picture alone when only one row wears it, its
# title, then its place. A tab that is folders (Qobuz's My Favorites: Albums, Artists, Tracks…) gives the first folder
# whose ROWS are albums, one named or pictured "album" looked in first. Kept two minutes per tab, player and count.

use strict;
use Plugins::MallardHelper::JS;
use Plugins::MallardHelper::AppSearch;
use Plugins::MallardHelper::Settings;

use constant KEEP => 2 * 60;
use constant TOP => 100;        # rows of the app's top page read
use constant PEEK => 24;        # rows of a folder read to judge it
use constant FOLDERS => 4;      # folders judged at most
use constant COUNT => 40;       # a carousel's albums
use constant MAX => 200;        # a grid's
use constant TOKENS => 200;     # tokens one act-all runs at most
my %kept;   # "id|player|count" → { at, value }

sub routes { ('home/app' => \&_app) }
sub posts { ('home/apps/add' => \&_add, 'apps/act-all' => \&_actAll) }

sub _t { Plugins::MallardHelper::JS::truthy(@_) }
sub _q { my $v = shift; ref $v eq 'ARRAY' ? $v->[0] : $v }
sub _s { my $v = shift; defined $v && !ref $v ? Plugins::MallardHelper::JS::str($v) : '' }
sub _opens { my $r = shift; ref $r eq 'HASH' && Plugins::MallardHelper::AppSearch::opens($r) ? 1 : 0 }

# The row of the app's top page [rows] that the tab [def] is (undef: none).
sub find {
	my ($def, $rows) = @_;
	return undef unless ref $def eq 'HASH' && ref $rows eq 'ARRAY';
	my @open = grep { _opens($_) } @$rows;
	my ($img, $title) = (_s($def->{image_path}), _s($def->{title}));
	if (length $img) {
		my @pic = grep { _s($_->{image_path}) eq $img } @open;
		my ($both) = grep { _s($_->{title}) eq $title } @pic;
		return $both if $both;
		return $pic[0] if @pic == 1;
	}
	my ($named) = grep { _s($_->{title}) eq $title } @open;
	return $named if $named;
	my $i = $def->{index} // 0;
	return $i =~ /^[0-9]+\z/ && $i < @$rows && _opens($rows->[$i]) ? $rows->[$i] : undef;
}

# A page's albums (its lines and everything not an album left out), [n] at most.
sub albums { my ($rows, $n) = @_; my @a = grep { Plugins::MallardHelper::AppSearch::isAlbum($_) } @{ $rows || [] }; splice @a, $n if $n && @a > $n; \@a }

# Whether a page is the albums themselves.
sub isAlbums { my $rows = shift; Plugins::MallardHelper::AppSearch::mostlyAlbums($rows || []) }

# A page of folders: the ones to judge, in order (one named or pictured "album" first), FOLDERS at most.
sub folders {
	my $rows = shift;
	my @f = grep { _opens($_) } @{ $rows || [] };
	my $al = sub { (_s($_[0]{title}) . ' ' . _s($_[0]{image_path})) =~ /album/i ? 1 : 0 };
	my @order = ((grep { $al->($_) } @f), (grep { !$al->($_) } @f));
	splice @order, FOLDERS if @order > FOLDERS;
	return \@order;
}

sub _browse {
	my ($token, $pid, $count, $cb) = @_;
	my $act = Plugins::MallardHelper::ApiApps::_lookup($token) or return $cb->(undef);
	Plugins::MallardHelper::ApiApps::run($act, $pid, 0, $count, sub { my $v = shift; $cb->($v ? ($v->{menu}{rows} || []) : undef) });
}

# The tab [def]'s albums for [pid], [count] at most, to [cb]: { installed, title, page, rows }, or undef (no answer).
sub albumsOf {
	my ($def, $pid, $count, $cb) = @_;
	my $title = $def->{title};
	Plugins::MallardHelper::ApiApps::list($pid, 0, sub {
		my ($app) = grep { $_->{tag} eq $def->{tag} } @{ (shift || {})->{apps} || [] };
		return $cb->({ installed => \0, title => $title, page => undef, rows => [] }) unless $app;
		Plugins::MallardHelper::ApiApps::run($app->{go}, $pid, 0, TOP, sub {
			my $v = shift or return $cb->(undef);
			my $tab = find($def, $v->{menu}{rows} || []) or return $cb->({ installed => \1, title => $title, page => undef, rows => [], missing => \1 });
			my $answer = sub { my ($go, $rows) = @_; $cb->({ installed => \1, title => $title, page => $go, rows => albums($rows, $count) }) };
			_browse($tab->{go}, $pid, $count, sub {
				my $rows = shift or return $cb->(undef);
				return $answer->($tab->{go}, $rows) if isAlbums($rows);
				my @look = @{ folders($rows) };
				my $next; $next = sub {
					my $f = shift @look or do { undef $next; return $answer->($tab->{go}, $rows) };   # no folder of albums: what albums it has
					_browse($f->{go}, $pid, PEEK, sub {
						my $got = shift;
						return $next->() unless $got && isAlbums($got);
						undef $next;
						_browse($f->{go}, $pid, $count, sub { my $all = shift or return $cb->(undef); $answer->($f->{go}, $all) });
					});
				};
				$next->();
			});
		});
	});
}

sub _defs { Plugins::MallardHelper::Settings::homeApps((Plugins::MallardHelper::ApiSettings::_settings())[0]{homeApps}) }

sub _app {
	my ($q, $done) = @_;
	my $id = _s(_q($q->{id}));
	my ($def) = grep { $_->{id} eq $id } @{ _defs() };
	return $done->(404, { error => 'That row is no longer on Home' }) unless $def;
	my $count = _s(_q($q->{count}));
	$count = $count =~ /^[0-9]{1,4}\z/ && $count > 0 ? ($count > MAX ? MAX : 0 + $count) : COUNT;
	my $pid = Plugins::MallardHelper::ApiApps::player(_q($q->{zone}));
	my $key = join '|', $id, $pid, $count;
	my $k = $kept{$key};
	return $done->(200, $k->{value}) if $k && time() - $k->{at} < KEEP;
	albumsOf($def, $pid, $count, sub {
		my $value = shift or return $done->(503, { error => "$def->{title} didn\x{2019}t answer", unavailable => \1 });
		$kept{$key} = { at => time(), value => $value };
		$done->(200, $value);
	});
}

# The tab asked to be added ([q]), as Settings.pm homeApps keeps it (undef: not one).
sub defOf {
	my $q = shift;
	return undef unless ref $q eq 'HASH';
	my ($tag, $title, $img) = (Plugins::MallardHelper::JS::trim(_s($q->{tag})), Plugins::MallardHelper::JS::trim(_s($q->{title})), _s($q->{image_path}));
	my ($def) = @{ Plugins::MallardHelper::Settings::homeApps([{ id => Plugins::MallardHelper::Settings::appId($tag, $title, $img), tag => $tag, title => $title, image_path => $img, index => _s($q->{index}) }]) };
	return $def;
}

sub _add {
	my ($q, $done) = @_;
	my $def = defOf($q) or return $done->(400, { error => 'Not a page that can go on Home' });
	my ($s) = Plugins::MallardHelper::ApiSettings::_settings();
	my $apps = Plugins::MallardHelper::Settings::homeApps($s->{homeApps});
	# the same tab already on Home, under the id it was added with (before item 271 an id named the picture alone)
	my ($had) = grep { $_->{id} eq $def->{id} || ($_->{tag} eq $def->{tag} && $_->{title} eq $def->{title} && ($_->{image_path} // '') eq ($def->{image_path} // '')) } @$apps;
	my $was = $had ? 1 : 0;
	$def = $had if $had;
	return $done->(409, { error => 'Home has 20 pages added already: switch one off first' }) if !$was && @$apps >= Plugins::MallardHelper::Settings::APPS_MAX;
	$apps = [ @$apps, $def ] unless $was;
	my $rows = Plugins::MallardHelper::Settings::repairHomeRows($s->{homeRows}, $apps);
	Plugins::MallardHelper::ApiSettings::_save({ homeRows => $rows, homeApps => $apps }, $done) or return;
	delete $kept{$_} for grep { index($_, "$def->{id}|") == 0 } keys %kept;
	$done->(200, { ok => \1, id => $def->{id}, title => $def->{title}, added => ($was ? \0 : \1), %{ Plugins::MallardHelper::ApiSettings::rowsAnswer($rows, $apps) } });
}

sub _actAll {
	my ($q, $done) = @_;
	my @tokens = grep { length } map { _s($_) } (ref $q->{tokens} eq 'ARRAY' ? @{ $q->{tokens} } : ());
	return $done->(400, { error => 'tokens required' }) unless @tokens;
	splice @tokens, TOKENS if @tokens > TOKENS;
	my $pid = Plugins::MallardHelper::ApiApps::player(_t($q->{zone_or_output_id}) ? $q->{zone_or_output_id} : $q->{zone});
	my ($ok, $failed, $expired) = (0, 0, 0);
	my $next; $next = sub {
		my $t = shift @tokens;
		unless (defined $t) {
			undef $next;
			return $done->(410, { error => "That page has expired \x{2014} open it again", expired => \1 }) if !$ok && $expired;
			return $done->(200, { ok => ($ok ? \1 : \0), done => 0 + $ok, failed => 0 + $failed });
		}
		my $act = Plugins::MallardHelper::ApiApps::_lookup($t) or do { $failed++; $expired++; return $next->() };
		Plugins::MallardHelper::ApiApps::run($act, $pid, 0, Plugins::MallardHelper::Apps::DEFAULT_COUNT, sub { $_[0] ? $ok++ : $failed++; $next->() });
	};
	$next->();
}

# For the tests.
sub _forget { %kept = () }

1;
