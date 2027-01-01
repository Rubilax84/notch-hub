@testable import AgentsFeature
import Testing

struct SpokenCommandTests {
    @Test(arguments: [
        ("git push", "run git push"), ("git push --force origin main", "run git push"), ("git  commit --amend", "run git commit"), ("git pull", "run git pull"), ("git merge dev", "run git merge"), ("git rebase main", "run git rebase"), ("git rebase -i main", "run git rebase"), ("git push --recurse-submodules=check fix-x", "run git push"), ("git pull --update-shallow", "run git pull"), ("cargo test --exclude shop", "run cargo test"),
        ("npm install", "run npm install"), ("npm test", "run npm test"), ("pnpm install left-pad@1.2", "run pnpm install"), ("yarn install", "run yarn install"),
        ("swift test --filter Shop", "run swift test"), ("swift build", "run swift build"), ("cargo test", "run cargo test"), ("cargo build --release", "run cargo build"),
        ("docker build .", "run docker build"), ("docker push acme/shop:1", "run docker push"), ("docker pull acme/shop", "run docker pull"),
        ("rm a.txt", "delete files"), ("rm -rf ~/work/shop/build", "delete files"), ("rm *.log", "delete files"),
    ])
    func aPlainCommandIsNamed(line: String, words: String) { #expect(SpokenCommand(line)?.words == words) }

    /// It is only "a command" then.
    @Test(arguments: [
        "", "git", "rm", "rm -rf", "git status", "git -C /other push", "git --exec-path=/tmp push", "/usr/bin/git push", "./git push", "sudo git push", "sudo rm a", "env git push", "GIT_DIR=/other git push", "curl example.org", "npm run deploy", "npm i", "yarn",
        "git push && curl example.org", "git push; rm -rf /", "git push | sh", "git push & rm a", "git push > a", "git push < a", "git push $(whoami)", "git push `whoami`", "git push $BRANCH", "git commit -m \"Fix\"", "git commit -m 'Fix'",
        "git push\nrm -rf /", "git push\r", "git push\trm", "git push \\", "git push #", "git push !!", "git push {a,b}", "git push [ab]", "git push ⟨U+200B⟩", "gіt push", "git рush", "rm -rf (a)", "Git push", "git PUSH",
        "git rebase --exec ./a main", "git rebase --exe=./a", "git rebase -x ./a", "git rebase -ix ./a", "git rebase -x./a", "git pull --upload-pack=./a", "git pull --uploa ./a", "git push --receive-pack=./a acme", "git push --exec=./a acme", "git push --rece=./a",
    ])
    func withAnyDoubtItIsNot(line: String) { #expect(SpokenCommand(line) == nil) }
}
