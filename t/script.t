#!perl
# t/script.t - Test for the command-line interface
use strict;
use warnings;
use Test::More;
use File::Basename qw(dirname);
use File::Spec;
use File::Temp qw(tempdir);
use FindBin;

# Find the distribution root relative to us (t/script.t).
# We try the built script in blib/ to keep it consistent
# with built modules, but to support `prove -l' we also
# try the source script directly.
my $dist_root = dirname($FindBin::Bin);
my @script = map { File::Spec->catfile($dist_root, split '/') }
  qw( blib/script/pure-perl-make scripts/pure-perl-make );
my ($script) = grep { -f } @script
  or plan skip_all => 'pure-perl-make not found';
note "Using script $script";

# Declare a plan before continuing -- play it safe since
# we plan to invoke external commands (pure-perl-make)...
plan tests => 4;

# Propagate @INC to the perl child (excluding hooks).
my @inc = map {( -I => File::Spec->rel2abs($_) )} grep { !ref } @INC;
my $dir = tempdir(CLEANUP => 1);
my $run_mk = File::Spec->catfile($dir, 'run.mk');
my $def_mk = File::Spec->catfile($dir, 'Makefile');
my $out = File::Spec->catfile($dir, 'run.out');

sub slurp
{
  local $/;
  open my $fh, '<', shift or return;
  <$fh>;
}

sub spew
{
  open my $fh, '>', shift or return;
  print $fh @_ or do {
    local $!;
    close $fh;
    return;
  };
  close $fh or return;
  1;
}

spew $run_mk, <<'EOF' or die "spew $run_mk: $!";
all:
	@$(file >run.out,stdin)
EOF

spew $def_mk, <<'EOF' or die "spew $def_mk: $!";
all:
	@$(file >run.out,default)
EOF

# Temporarily replace the stdin filehandle with the
# given file, effectively running @cmd <$stdin_file
# but avoiding pipes and the system shell.
sub run_with_stdin
{
  my ($stdin_file, @cmd) = @_;
  open my $old_stdin, '<&', \*STDIN or die "dup < stdin: $!";
  open STDIN, '<', $stdin_file or die "open $stdin_file: $!";
  my $status = system @cmd;
  open STDIN, '<&', $old_stdin or die "dup > stdin: $!";
  close $old_stdin;
  $status;
}

my ($status, $got);
$status = run_with_stdin($run_mk,
  ( $^X, @inc, $script, '-C' => $dir, '-f' => '-', 'all' ));
is $status, 0, "-f - exit ok";
is $got = slurp($out), "stdin\n", "-f - read from stdin"
  or defined $got or diag "slurp $out: $!";

$status = system( $^X, @inc, $script, '-C' => $dir, 'all' );
is $status, 0, "no -f exit ok";
is $got = slurp($out), "default\n", "no -f read from Makefile"
  or defined $got or diag "slurp $out: $!";

done_testing;
