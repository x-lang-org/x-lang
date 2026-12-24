import errors
import os
import testing
import user

function test_user_database_full() {
    let passwd = "# comment\nroot:x:0:0:root:/root:/bin/bash\n\nalice:x:1000:1000:Alice Example:/home/alice:/bin/sh\nbob:x:1001:1001::/home/bob:/bin/zsh\n"
    let accounts = user.parse_passwd_text(passwd)
    testing.equal(accounts.length(), 3)
    testing.equal(accounts[0].username, "root")
    testing.equal(accounts[0].uid, "0")
    testing.equal(accounts[1].username, "alice")
    testing.equal(accounts[1].name, "Alice Example")
    testing.equal(accounts[1].home_dir, "/home/alice")
    when user.find_user_in_text(passwd, "alice") is {
        Option.some(value: found) => { testing.equal(found.uid, "1000") }
        Option.none => { testing.fail("alice should be found") }
    }
    when user.find_user_by_id_in_text(passwd, "1001") is {
        Option.some(value: found) => { testing.equal(found.username, "bob") }
        Option.none => { testing.fail("uid 1001 should be found") }
    }
    testing.is_none(user.find_user_in_text(passwd, "nobody"))
    testing.is_none(user.parse_passwd_line("broken:line"))
    testing.is_none(user.parse_passwd_line("# root:x:0:0:r:/root:/bin/sh"))

    let groups_text = "root:x:0:\nwheel:x:10:alice,bob\nusers:x:100:alice\nstaff:x:50:\n# comment\n"
    let groups = user.parse_group_text(groups_text)
    testing.equal(groups.length(), 4)
    testing.equal(groups[1].name, "wheel")
    testing.equal(groups[1].gid, "10")
    when user.find_group_in_text(groups_text, "users") is {
        Option.some(value: group) => { testing.equal(group.gid, "100") }
        Option.none => { testing.fail("users group should be found") }
    }
    when user.find_group_by_id_in_text(groups_text, "50") is {
        Option.some(value: group) => { testing.equal(group.name, "staff") }
        Option.none => { testing.fail("gid 50 should be found") }
    }
    testing.is_none(user.find_group_in_text(groups_text, "missing"))
    let alice = accounts[1]
    let supplemental = user.group_ids_from_text(alice, groups_text)
    testing.equal(supplemental.length(), 2)
    testing.equal(supplemental[0], "10")
    testing.equal(supplemental[1], "100")
    let carol = User(uid: "1002", gid: "200", username: "carol", name: "Carol", home_dir: "/home/carol")
    testing.equal(user.group_ids_from_text(carol, groups_text).length(), 0)

    // Existing account lookup still works on the running platform.
    when user.current() is {
        Result.ok(value: account) => {
            when user.lookup(account.username) is {
                Result.ok(value: found) => { testing.equal(found.uid, account.uid) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_error(user.lookup("definitely-no-such-user-xyz")))
    testing.is_true(errors.is_error(user.lookup_group("definitely-no-such-group-xyz")))
    testing.is_true(errors.is_error(user.lookup_group_id("999999999")))
}


function main() {
    let current = user.current()
    when current is {
        Result.ok(value: account) => {
            testing.is_true(account.uid.length() > 0)
            testing.is_true(account.gid.length() > 0)
            testing.is_true(account.username.length() > 0)
            when user.lookup(account.username) is {
                Result.ok(value: found) => { testing.equal(found.uid, account.uid) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when user.lookup_id(account.uid) is {
                Result.ok(value: found) => { testing.equal(found.username, account.username) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when user.group_ids(account) is {
                Result.ok(value: ids) => { testing.is_true(ids.length() >= 1) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when user.lookup("no-such-user-xyz") is {
        Result.ok(value: ignored) => { testing.fail("expected failure") }
        Result.error(problem: e) => {
            testing.equal(errors.kind_code(e.kind), errors.kind_code(ErrorKind.not_found))
        }
    }
    when user.lookup_group_id("0") is {
        Result.ok(value: group) => { testing.is_true(group.gid.length() > 0) }
        Result.error(problem: ignored) => { }
    }
    testing.is_true(errors.is_error(user.lookup_group("staff")))
    test_user_database_full()
    print("user ok")
}
