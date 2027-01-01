# -*- sh-shell: bash; -*-

source test/support/setup-shunit2.sh
source test/support/setup-default-chnode.sh

setUp() {
    CHNODE_NODES=("${__ORG_CHNODE_NODES[@]}")
    chnode --reset
}

test_chnode_use_and_reset() {
    chnode node-8

    assertEquals 0 $?
    assertEquals "$CHNODE_NODES_DIR/node-8.1.0/bin" "$(__get_nth_path_component 0)"
    assertEquals "$CHNODE_NODES_DIR/node-8.1.0" "$CHNODE_ROOT"
    assertEquals "use: node-8.1.0" "$(node)"

    local expected_output
    expected_output=$(
        cat <<END
   iojs-3.3.1
   node-10.11.0
 * node-8.1.0
   node-9.11.2
   node-9.11.2-rc1
END
    )

    local actual_output
    actual_output=$(chnode)

    assertEquals 0 $?
    assertEquals "$expected_output" "$actual_output"
    assertEquals "$CHNODE_NODES_DIR/node-8.1.0" "$CHNODE_ROOT"

    chnode --reset

    assertEquals 0 $?

    [[ "$PATH" != *node-8* ]] || fail "\$PATH shouldn't contain node-8"

    expected_output=$(
        cat <<END
   iojs-3.3.1
   node-10.11.0
   node-8.1.0
   node-9.11.2
   node-9.11.2-rc1
END
    )

    actual_output=$(chnode)

    assertEquals 0 $?
    assertEquals "$expected_output" "$actual_output"
    assertNull "\$CHNODE_ROOT must be null" "$CHNODE_ROOT"
}

test_chnode_list_preserves_backslashes_in_node_names() {
    # Zsh's echo interprets escape sequences
    local selected='selected-\n-\101' unselected='unselected-\n-\101'
    fixture_make_nodes "$CHNODE_NODES_DIR" "$selected"
    CHNODE_NODES=("$CHNODE_NODES_DIR/$selected" "$CHNODE_NODES_DIR/$unselected")

    chnode "$selected"

    assertEquals 0 $?

    local expected_output
    expected_output=$(
        cat <<END
 * $selected
   $unselected
END
    )

    local actual_output
    actual_output=$(chnode)

    assertEquals 0 $?
    assertEquals "$expected_output" "$actual_output"
}

test_use_selects_last_match_when_many_candidates() {
    chnode 11

    assertEquals 0 $?
    assertEquals "$CHNODE_NODES_DIR/node-9.11.2-rc1" "$CHNODE_ROOT"
}

test_use_prefers_exact_match() {
    chnode node-9.11.2

    assertEquals 0 $?
    assertEquals "$CHNODE_NODES_DIR/node-9.11.2" "$CHNODE_ROOT"
}

test_error_when_selecting_unknown_node() {
    local message
    message=$(chnode nosuch 2>&1)

    assertEquals 1 $?
    assertEquals "chnode: unknown Node.js: nosuch" "$message"
}

test_error_when_selecting_node_having_no_executable() {
    CHNODE_NODES+=("$CHNODE_NODES_DIR/nosuchdir")

    local message
    message=$(chnode nosuchdir 2>&1)

    assertEquals 1 $?
    assertEquals "chnode: $CHNODE_NODES_DIR/nosuchdir/bin/node not executable" "$message"
}

test_use_exports_chnode_root_and_path_vars() {
    chnode node-8

    assertEquals 0 $?
    assertEquals "$CHNODE_NODES_DIR/node-8.1.0" "$(printenv CHNODE_ROOT)"
    [[ $(printenv PATH) == "$CHNODE_ROOT"/bin* ]] || fail "\$PATH should start with \$CHNODE_ROOT/bin, \$PATH=$PATH"
}

test_chnode_use_preserves_path_order_when_changing_nodes() {
    local actual_paths

    # shellcheck disable=SC2030
    actual_paths=$(
        PATH=/suffix:$PATH

        chnode node-8
        echo "0,$?,$CHNODE_ROOT,$(__get_nth_path_component 0),$(__get_nth_path_component 1)"

        PATH=/prefix:$PATH

        chnode node-10
        echo "1,$?,$CHNODE_ROOT,$(__get_nth_path_component 0),$(__get_nth_path_component 1),$(__get_nth_path_component 2)"

        chnode --reset
        echo "2,$?,$CHNODE_ROOT,$(__get_nth_path_component 0),$(__get_nth_path_component 1)"
    )

    local expected_paths
    expected_paths=$(
        cat <<END
0,0,$CHNODE_NODES_DIR/node-8.1.0,$CHNODE_NODES_DIR/node-8.1.0/bin,/suffix
1,0,$CHNODE_NODES_DIR/node-10.11.0,/prefix,$CHNODE_NODES_DIR/node-10.11.0/bin,/suffix
2,0,,/prefix,/suffix
END
    )

    assertEquals "$expected_paths" "$actual_paths"
}

test_chnode_use_adds_to_path_when_path_lacks_selected_node() {
    local actual

    # shellcheck disable=SC2030,SC2031
    actual=$(
        org_path=$PATH

        chnode node-8
        echo "0,$?,$CHNODE_ROOT,$(__get_nth_path_component 0)"

        PATH=/prefix:$org_path

        chnode node-10
        echo "1,$?,$CHNODE_ROOT,$(__get_nth_path_component 0),$(__get_nth_path_component 1)"
        node
    )

    local expected
    expected=$(
        cat <<END
0,0,$CHNODE_NODES_DIR/node-8.1.0,$CHNODE_NODES_DIR/node-8.1.0/bin
1,0,$CHNODE_NODES_DIR/node-10.11.0,$CHNODE_NODES_DIR/node-10.11.0/bin,/prefix
use: node-10.11.0
END
    )

    assertEquals "$expected" "$actual"
}

test_chnode_use_and_reset_when_node_has_glob_characters() {
    local name actual expected

    for name in 'glob-[x]' 'glob-*' 'glob-?'; do
        fixture_make_nodes "$CHNODE_NODES_DIR" "$name"

        actual=$(
            CHNODE_NODES+=("$CHNODE_NODES_DIR/$name")
            PATH=/suffix:$PATH
            org_path=$PATH

            chnode "$name"
            echo "0,$?,$CHNODE_ROOT"
            [[ $PATH == "$CHNODE_NODES_DIR/$name/bin:$org_path" ]] || echo "unexpected PATH after use: $PATH"

            chnode node-8
            echo "1,$?,$CHNODE_ROOT"
            [[ $PATH == "$CHNODE_NODES_DIR/node-8.1.0/bin:$org_path" ]] || echo "unexpected PATH after change: $PATH"

            chnode "$name"
            chnode --reset
            echo "2,$?,$CHNODE_ROOT"
            [[ $PATH == "$org_path" ]] || echo "unexpected PATH after reset: $PATH"
        )

        expected=$(
            cat <<END
0,0,$CHNODE_NODES_DIR/$name
1,0,$CHNODE_NODES_DIR/node-8.1.0
2,0,
END
        )

        assertEquals "$expected" "$actual"
    done
}

test_reset_clears_hash() {
    chnode node-8

    assertEquals 0 $?

    __populate_hash

    chnode --reset

    assertEquals 0 $?

    local expected_output
    if [[ -n ${ZSH_VERSION:-} ]]; then
        expected_output=
    else
        expected_output='hash: hash table empty'
    fi

    assertEquals "$expected_output" "$(hash)"
}

test_use_clears_hash() {
    __populate_hash

    chnode node-8

    assertEquals 0 $?

    local expected_output
    if [[ -n ${ZSH_VERSION:-} ]]; then
        expected_output=
    else
        expected_output='hash: hash table empty'
    fi

    assertEquals "$expected_output" "$(hash)"
}

__get_nth_path_component() {
    local n=${1:-0}
    # shellcheck disable=SC2031
    awk -F: "{ print \$($n+1) }" <<<"$PATH"
}

__populate_hash() {
    uname >/dev/null
}

SHUNIT_PARENT=$0 source "$SHUNIT2"
