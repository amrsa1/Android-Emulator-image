const $ = selector => document.querySelector(selector);
const $$ = selector => [...document.querySelectorAll(selector)];

const menu = $('.menu');
function toggleMenu(open) {
  $('#nav').classList.toggle('open', open);
  menu.setAttribute('aria-expanded', String(open));
}
menu.onclick = () => toggleMenu(menu.getAttribute('aria-expanded') === 'false');
document.addEventListener('click', event => {
  if (!menu.contains(event.target)) toggleMenu(false);
});
document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && menu.getAttribute('aria-expanded') === 'true') {
    toggleMenu(false);
    menu.focus();
  }
});

function select(button) {
  for (const sibling of button.parentElement.querySelectorAll('button')) {
    sibling.setAttribute('aria-pressed', String(sibling === button));
  }
}

const macRequirements = $('#requirements').textContent;
const linuxRequirements = 'Use Bash on a native ARM64 or x86-64 Linux host with Docker Engine, Compose and access to /dev/kvm. The build selects the Android image for your CPU.';
const passwordHint = $('#hint').textContent;
const clone = [
  'git clone https://github.com/amrsa1/Android-Emulator-image.git',
  'cd Android-Emulator-image'
];
function renderCommands() {
  const mac = $('[data-os="mac"]').getAttribute('aria-pressed') === 'true';
  const vnc = $('[data-mode="vnc"]').getAttribute('aria-pressed') === 'true';
  const commands = mac ? [
    'brew install lima',
    'docker compose version',
    ...clone,
    vnc ? './macos.sh vnc && open vnc://127.0.0.1:5900' : './macos.sh up'
  ] : [
    ...clone,
    'export KVM_GID="$(stat -c \'%g\' /dev/kvm)"',
    'export COMPOSE_FILE=docker-compose.yml:compose.kvm.yml' + (vnc ? ':compose.vnc.yml' : ''),
    ...(vnc ? [
      'read -rs -p "Temporary VNC password (8 characters): " VNC_PASSWORD &&',
      'export VNC_PASSWORD &&'
    ] : []),
    'docker compose up --build --wait &&',
    'docker compose exec -T android-service /verify_boot.sh'
  ];

  $('#commands').textContent = commands.join('\n');
  $('#requirements').textContent = mac ? macRequirements : linuxRequirements;
  $('#hint').textContent = !vnc
    ? 'Wait for the build and boot checks to finish. Appium listens at http://127.0.0.1:4723. The first build may take several minutes.'
    : mac ? passwordHint
    : 'Choose a temporary eight-character password. After startup, connect a local VNC viewer to 127.0.0.1:5900 with that password.';
  $('#teardown').textContent = mac ? './macos.sh down'
    : 'docker compose down' + (vnc ? '\nunset VNC_PASSWORD' : '');
}

for (const button of $$('[data-os], [data-mode]')) {
  button.onclick = () => {
    select(button);
    renderCommands();
  };
}
renderCommands();

const toast = $('.toast');
let messageTimeout;
for (const button of $$('[data-copy]')) {
  button.onclick = async () => {
    const source = document.getElementById(button.dataset.copy);
    try {
      await navigator.clipboard.writeText(source.textContent);
      toast.textContent = 'Copied to clipboard';
    } catch {
      const selection = window.getSelection();
      selection.selectAllChildren(source);
      toast.textContent = 'Text selected. Copy it with Ctrl+C or ⌘C.';
    }
    toast.classList.add('visible');
    clearTimeout(messageTimeout);
    messageTimeout = setTimeout(() => toast.classList.remove('visible'), 2300);
  };
}

const shots = $$('[data-shot]');
const screenshot = $('#shot');
const descriptions = [
  screenshot.alt,
  'Android Apps page with Appium Settings listed beside the container terminal on the VNC desktop',
  'Android 16 Settings captured with ADB after the UiAutomator2 test'
];
const dialog = $('dialog');
let selected = 0;
function showShot(index) {
  selected = (index + shots.length) % shots.length;
  const button = shots[selected];
  select(button);
  screenshot.src = 'assets/' + button.dataset.shot + '.png';
  screenshot.alt = descriptions[selected];
  if (dialog.open) {
    $('dialog img').src = screenshot.src;
    $('dialog img').alt = screenshot.alt;
    $('dialog span').textContent = button.querySelector('b').textContent;
  }
}
shots.forEach((button, index) => {
  button.onclick = () => showShot(index);
});
$('.screen').onclick = () => {
  dialog.showModal();
  showShot(selected);
};
$('.close').onclick = () => dialog.close();
for (const button of $$('[data-offset]')) {
  button.onclick = () => showShot(selected + Number(button.dataset.offset));
}
dialog.addEventListener('keydown', event => {
  if (event.key === 'ArrowLeft') showShot(selected - 1);
  if (event.key === 'ArrowRight') showShot(selected + 1);
});
dialog.addEventListener('click', event => {
  if (event.target === dialog) dialog.close();
});
