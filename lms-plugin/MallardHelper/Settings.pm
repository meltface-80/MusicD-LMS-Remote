package Plugins::MallardHelper::Settings;

# THE APP'S SETTINGS, IN THE PLUGIN (bug-list item 70, Step 3): a port of lib/features.js's rules — the opt-in features
# (a flag is on only when stored true), and the Home rows' layout repaired (unknown ids dropped, each once, every known row
# there: one the stored layout has never heard of is appended switched ON). The settings are the store's "settings"
# (lms-settings.json without the login, address or keys). lib/plugin-parity.test.js holds it to the server's.
# A plugin's page added to Home (owner, 6 Dec, item 270: a long press on a Qobuz tab) is a row of its own, "app:<tag>:<key>",
# defined in the settings' homeApps ([{ id, tag, title, image_path, index }], homeApps() below); the layout keeps such a row
# only while its definition is there, and one it lacks goes at the TOP, switched on (just added: seen at once).

use strict;
use Plugins::MallardHelper::JS;

our @FEATURE_IDS = qw(labels smartPicks shelf diagnostics);
our @HOME_ROW_IDS = qw(bookmarks unplayed history favourites phone downloads picks random timemachine library lotw genres later wishlist lbforyou lbnew);

# A JSON false (JavaScript's === false), or the plugin's own \0 (item 271: a row repaired once, read again, was "SCALAR(…)":
# true, so every answer to a save switched the off rows back on).
sub _isFalse { my $v = shift; return 0 unless ref $v; return ($$v ? 0 : 1) if ref $v eq 'SCALAR'; "$v" =~ /^(?:0|false)$/ ? 1 : 0 }
sub _isTrue { my $v = shift; return 0 unless ref $v; return ($$v ? 1 : 0) if ref $v eq 'SCALAR'; !_isFalse($v) && "$v" =~ /^(?:1|true)$/ ? 1 : 0 }
sub isBool { my $v = shift; ref $v && (_isTrue($v) || _isFalse($v)) ? 1 : 0 }

use constant APPS_MAX => 20;

# The plugins' pages added to Home, as stored, cleaned: each { id, tag, title, image_path?, index }, each id once, 20 at most.
sub homeApps {
	my $list = shift;
	my (@out, %seen);
	for my $a (ref $list eq 'ARRAY' ? @$list : ()) {
		next unless ref $a eq 'HASH';
		my ($id, $tag, $title) = map { defined $a->{$_} && !ref $a->{$_} ? '' . $a->{$_} : '' } qw(id tag title);
		next unless $id =~ /^app:[A-Za-z0-9_.\-]{1,40}:[0-9a-f]{6,32}\z/ && $tag =~ /^[A-Za-z0-9_.\-]{1,40}\z/ && length $title && length $title <= 100 && !$seen{$id}++;
		my $img = defined $a->{image_path} && !ref $a->{image_path} && length $a->{image_path} <= 300 ? '' . $a->{image_path} : undef;
		my $i = defined $a->{index} && !ref $a->{index} && "$a->{index}" =~ /^[0-9]{1,4}\z/ ? 0 + $a->{index} : 0;
		push @out, { id => $id, tag => $tag, title => $title, (defined $img && length $img ? (image_path => $img) : ()), index => $i };
		last if @out >= APPS_MAX;
	}
	return \@out;
}

# The id a plugin's page added to Home goes by: its app and what names the row — its picture AND its title (item 271: Qobuz's
# tabs all wear one picture, so the picture alone gave My Purchases New Releases' id), else its title.
sub appId {
	my ($tag, $title, $image) = @_;
	require Digest::MD5;
	my $what = defined $image && length $image ? "pic:$image\ntitle:" . ($title // '') : 'title:' . ($title // '');
	utf8::encode($what) if utf8::is_utf8($what);
	return 'app:' . $tag . ':' . substr(Digest::MD5::md5_hex($what), 0, 10);
}

# The Home rows as stored, repaired: [{ id, on }] for every known row, and for every page added ([apps], homeApps()).
sub repairHomeRows {
	my ($stored, $apps) = @_;
	my @added = map { $_->{id} } @{ homeApps($apps) };
	my %valid = map { $_ => 1 } @HOME_ROW_IDS, @added;
	my (@out, %seen);
	if (ref $stored eq 'ARRAY') {
		for my $r (@$stored) {
			my $id = ref $r eq 'HASH' && defined $r->{id} && !ref $r->{id} && !Plugins::MallardHelper::JS::isNum($r->{id}) ? $r->{id} : undef;   # a string id
			next if !defined $id || !$valid{$id} || $seen{$id}++;
			push @out, { id => $id, on => (_isFalse($r->{on}) ? \0 : \1) };
		}
	}
	# A missing row in its own place (lib/features.js): after the nearest row before it that the layout has, else the top.
	for my $i (0 .. $#HOME_ROW_IDS) {
		my $id = $HOME_ROW_IDS[$i];
		next if $seen{$id}++;
		my $at = 0;
		J: for (my $j = $i - 1; $j >= 0; $j--) { for my $k (0 .. $#out) { if ($out[$k]{id} eq $HOME_ROW_IDS[$j]) { $at = $k + 1; last J } } }
		splice @out, $at, 0, { id => $id, on => \1 };
	}
	unshift @out, map { +{ id => $_, on => \1 } } grep { !$seen{$_}++ } reverse @added;   # a page just added: at the top
	return \@out;
}

# The Home rows a plugin brings, by the plugin's command tag (item 274; the MPP knows it by the same tag).
our %ROW_PLUGIN = (lbforyou => 'listenbrainzfreshreleases', lbnew => 'listenbrainzfreshreleases', timemachine => 'audiotimemachine');   # timemachine: Audio Time-Machine (item 311)

# The rows whose plugin Lyrion lacks, in the layout's order: [has] answers a tag 1 (there), 0 (not) or undef (can't say,
# which hides nothing); no [has], none.
sub absentRows {
	my $has = shift;
	return [] unless ref $has eq 'CODE';
	my %known;
	return [ grep { my $t = $ROW_PLUGIN{$_}; defined $t && do { $known{$t} = $has->($t) unless exists $known{$t}; defined $known{$t} && !$known{$t} } } @HOME_ROW_IDS ];
}

# Every feature's flag: on only when stored true.
sub features { my $s = shift || {}; return { map { ($_ => (_isTrue($s->{$_}) ? \1 : \0)) } @FEATURE_IDS } }

# Whether feature [id] is on, as Perl reads it (1/0: features()'s \0 is a reference, and a reference is always TRUE).
sub enabled { my ($s, $id) = @_; _isTrue((ref $s eq 'HASH' ? $s : {})->{$id}) ? 1 : 0 }

# For the parity test: the ids are the server's.
sub _ids { { features => [@FEATURE_IDS], rows => [@HOME_ROW_IDS] } }

1;
