package Plugins::MallardHelper::Skin::FromMaterial;

# The Mallard skin's ONE window onto an installed Material (bug-list item 298; owner: "whatever Mallard becomes must work
# with stock Material as well as any altered Material like mine" — both are Plugins::MaterialSkin). Other plugins hand
# their home rows, row actions, CSS and JS to Material alone (registerHomeExtra, registerCustomAction, registerPluginCSS/JS,
# the shared actions.json), so the skin reads Material's lists as well as its own. (Their messages, `material-skin
# notification`, need nothing here: Lyrion's push channel matches a subscription by its `notification` alone, so the
# skin's page receives them as Material's does — forwarding them showed every message twice, on both skins.)
#   - READ ONLY: nothing here registers, writes or changes anything of Material's;
#   - found at the moment of asking (->can on Material's package: Material may start after the skin, or not at all), each
#     call inside an eval; with no Material every answer is "nothing", never an error;
#   - the skin's own entries come first, and an id it has is never replaced by Material's.
# This file is the skin build's overlay (tools/skin/overlay), the one file allowed to name Material (names.js READS_MATERIAL).

use strict;

use JSON::XS;
use Slim::Utils::Log;
use Slim::Utils::Prefs;

my $log = logger('plugin.mallard-skin');
my $MATERIAL = 'Plugins::MaterialSkin::Plugin';

# Material's function [name], when a Material is running that has it.
sub _material {
	my $name = shift;
	return $MATERIAL->can($name);
}

# Whether a Material is running (stock or another build of it).
sub present {
	return _material('getPluginVersion') ? 1 : 0;
}

# A third-party home row [id] Material knows (its registration: id, title, handler…), or undef.
sub homeExtra {
	my $id = shift;
	my $f = _material('getHomeExtra') or return undef;
	my $extra = eval { $f->($id) };
	$log->warn("Material's home row $id: $@") if $@;
	return ref $extra eq 'HASH' && ref $extra->{handler} eq 'CODE' ? $extra : undef;
}

# [own] home row ids followed by Material's that [own] lacks.
sub homeExtraIds {
	my @own = @_;
	my $f = _material('getHomExtrasIDs') or return @own;
	my %seen = map { $_ => 1 } @own;
	my @theirs = eval { $f->() };
	return (@own, grep { defined $_ && !$seen{$_}++ } @theirs);
}

# [own] (the skin's third-party row list, JSON text) with Material's rows it lacks appended, as JSON text.
sub homeItems {
	my $own = shift;
	my $f = _material('getHomeExtra3rdPartyItems') or return $own;
	my $json = JSON::XS->new;   # characters in, characters out: both lists are decoded text
	my $mine = eval { $json->decode($own) } || [];
	my $theirs = eval { $json->decode($f->()) };
	return $own unless ref $theirs eq 'ARRAY' && @$theirs;
	my %seen = map { (ref $_ eq 'HASH' ? $_->{id} : '') => 1 } @$mine;
	push @$mine, grep { ref $_ eq 'HASH' && defined $_->{id} && !$seen{$_->{id}}++ } @$theirs;
	return $json->encode($mine);
}

# [own] (a list ref of "plugins/…" paths) followed by Material's list [getter] (getPluginCSS / getPluginJS) that it lacks.
sub files {
	my ($own, $getter) = @_;
	my $f = _material($getter) or return $own;
	my $theirs = eval { $f->() };
	return $own unless ref $theirs eq 'ARRAY' && @$theirs;
	my %seen = map { $_ => 1 } @$own;
	return [ @$own, grep { defined $_ && /^plugins\// && !$seen{$_}++ } @$theirs ];
}

# Two action tables ({ section => [action…] }) as one: [a]'s sections, then [b]'s actions added to them. A section
# either names with no actions stays, empty: that is how a plugin says "no generic actions on my rows".
sub _merge {
	my ($a, $b) = @_;
	my %out = map { $_ => [ @{ ref $a->{$_} eq 'ARRAY' ? $a->{$_} : [] } ] } keys %$a;
	for my $section (keys %$b) {
		next unless ref $b->{$section} eq 'ARRAY';
		push @{ $out{$section} ||= [] }, grep { ref $_ eq 'HASH' } @{ $b->{$section} };
	}
	return \%out;
}

# [own] registered actions with those plugins registered with Material (its `plugin-actions` answer).
sub actions {
	my $own = shift || {};
	_material('registerCustomAction') or return $own;
	my $req = eval { Slim::Control::Request::executeRequest(undef, ['material-skin', 'plugin-actions']) };
	my $text = $req && eval { $req->getResult('actions') };
	return $own unless $text;
	my $theirs = eval { JSON::XS->new->decode($text) };
	return ref $theirs eq 'HASH' ? _merge($own, $theirs) : $own;
}

# The actions FILE the skin serves: its own at [ownPath] (if any) and, while a Material runs, Material's shared one
# (<prefs>/material-skin/actions.json, which plugins and the user write), as JSON text; undef when Material's adds
# nothing (the caller then serves its own as it always did). A file either side can't read is left out, never guessed.
sub actionsFile {
	my $ownPath = shift;
	present() or return undef;
	my $theirs = _readActions(Slim::Utils::Prefs::dir() . '/material-skin/actions.json');
	return undef unless $theirs && %$theirs;
	my $own = -e $ownPath ? _readActions($ownPath) : {};
	return undef unless $own;
	return JSON::XS->new->canonical->encode(_merge($own, $theirs));
}

sub _readActions {
	my $path = shift;
	return {} unless -e $path;
	open(my $fh, '<:raw', $path) or return undef;
	local $/;
	my $bytes = <$fh>;
	close $fh;
	return {} unless defined $bytes && $bytes =~ /\S/;
	my $data = eval { JSON::XS->new->utf8->relaxed->decode($bytes) };
	return ref $data eq 'HASH' ? $data : undef;
}

1;
