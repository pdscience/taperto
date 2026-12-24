/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{vue,js,ts}'],
  theme: {
    extend: {
      colors: {
        brand: {50:'#effaf8',100:'#d7f2ec',600:'#0f766e',700:'#115e59',800:'#134e4a',900:'#0f3d3a'},
        warm:{100:'#fef3c7',400:'#fbbf24',500:'#f59e0b',600:'#d97706'}
      },
      fontFamily: { sans:['Inter','system-ui','sans-serif'], display:['Fraunces','Georgia','serif'] },
      boxShadow: { soft:'0 10px 30px rgba(15,61,58,.10)', lift:'0 18px 40px rgba(15,61,58,.16)' }
    }
  },
  plugins: [],
}
