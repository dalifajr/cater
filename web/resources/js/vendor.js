import * as bootstrap from 'bootstrap';
import axios from 'axios';
import Chart from 'chart.js/auto';
import Swal from 'sweetalert2';
import QRCode from 'qrcode';

window.bootstrap = bootstrap;
window.axios = axios;
window.axios.defaults.headers.common['X-Requested-With'] = 'XMLHttpRequest';
window.Chart = Chart;
window.Swal = Swal;
window.ViteQRCode = QRCode;
