package Plugins::MallardHelper::LyrionLibraries;

# LYRION'S OWN LIBRARY VIEWS IN FOCUS (bug-list item 295; a user, 14 Dec: "choose one of Lyrion's views in Focus, layer
# Focus's choices on top of it"). Lyrion keeps each library view's albums in library_album (VirtualLibraries fills it after
# every scan and when a view is registered); a view is known by its short real id (8 hex) and named by
# VirtualLibraries->getNameForId. Mallard's OWN views (LyrionViews.pm, ids mallard-tag:/mallard-bookmark:) are left out:
# Focus has Tags already, and a bookmark is Mallard's own. Views.pm's facet `lib` reads current() through $Views::LIBS.
#   current()    { of => { album id => [view ids] }, names => { view id => name } }, undef while Lyrion has none
#   signature()  changes when the views or their albums do (the kept answers' key, Api.pm _kept)

use strict;
use Time::HiRes ();
use Digest::MD5 ();

use constant FRESH => 60;   # Lyrion's views read at most once a minute (one query, on Lyrion's one thread)

my ($readAt, $cur, $sig) = (0, undef, '0');

sub _VL { 'Slim::Music::VirtualLibraries' }

sub _read {
	return if $readAt && Time::HiRes::time() - $readAt < FRESH;
	$readAt = Time::HiRes::time();
	my $all = eval { _VL()->getLibraries() };
	return unless ref $all eq 'HASH';
	my %names;
	for my $real (keys %$all) {
		my $l = $all->{$real};
		next unless ref $l eq 'HASH' && !(($l->{id} // '') =~ /^mallard-/);
		my $n = eval { _VL()->getNameForId($real) } || $l->{name} || $real;
		$names{"$real"} = "$n";
	}
	unless (%names) { ($cur, $sig) = (undef, '0'); return }
	my $dbh = eval { Slim::Schema->dbh } or return;
	my @ids = sort keys %names;
	my $got = eval { $dbh->selectall_arrayref('SELECT library, album FROM library_album WHERE library IN (' . join(',', ('?') x @ids) . ')', undef, @ids) }
		or return;   # the database busy: what was read last
	my (%of, %n);
	for (@$got) { push @{ $of{ '' . $_->[1] } }, '' . $_->[0]; $n{ '' . $_->[0] }++ }
	$cur = { of => \%of, names => \%names };
	my $s = join "\x1f", map { join "\x1e", $_, $names{$_}, $n{$_} || 0 } @ids;
	utf8::encode($s);   # a name is text: MD5 takes bytes
	$sig = Digest::MD5::md5_hex($s);
}

sub current   { _read(); return $cur }
sub forget    { $readAt = 0 }   # a view renamed or deleted from Mallard (item 305): read again at the next ask
sub signature { _read(); return $sig }

sub init { $Plugins::MallardHelper::Views::LIBS = \&current }

1;
